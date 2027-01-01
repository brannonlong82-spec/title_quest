package main

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"strconv"
	"strings"
	"time"
)

const stripeAPIBase = "https://api.stripe.com"

var stripeHTTPClient = &http.Client{Timeout: 15 * time.Second}

func stripeSecretKey() string {
	return strings.TrimSpace(os.Getenv("STRIPE_SECRET_KEY"))
}

func stripeWebhookSecret() string {
	return strings.TrimSpace(os.Getenv("STRIPE_WEBHOOK_SECRET"))
}

func stripeConfigured() bool {
	return stripeSecretKey() != ""
}

func stripeTrialDays() int {
	raw := strings.TrimSpace(os.Getenv("STRIPE_TRIAL_DAYS"))
	if raw == "" {
		return 30
	}
	n, err := strconv.Atoi(raw)
	if err != nil || n < 0 {
		return 30
	}
	return n
}

func stripePriceIDForPlan(tier, cycle string) string {
	t := strings.ToLower(strings.TrimSpace(tier))
	c := strings.ToLower(strings.TrimSpace(cycle))
	switch t {
	case "basic":
		return strings.TrimSpace(os.Getenv("STRIPE_PRICE_BASIC_ANNUAL"))
	case "silver":
		if c == "monthly" {
			return strings.TrimSpace(os.Getenv("STRIPE_PRICE_SILVER_MONTHLY"))
		}
		return strings.TrimSpace(os.Getenv("STRIPE_PRICE_SILVER_ANNUAL"))
	case "gold":
		if c == "monthly" {
			return strings.TrimSpace(os.Getenv("STRIPE_PRICE_GOLD_MONTHLY"))
		}
		return strings.TrimSpace(os.Getenv("STRIPE_PRICE_GOLD_ANNUAL"))
	default:
		return ""
	}
}

func stripeTierAndCycleForPrice(priceID string) (tier, cycle string, ok bool) {
	pid := strings.TrimSpace(priceID)
	if pid == "" {
		return "", "", false
	}
	mapping := []struct {
		envVar string
		tier   string
		cycle  string
	}{
		{"STRIPE_PRICE_BASIC_ANNUAL", "basic", "annual"},
		{"STRIPE_PRICE_SILVER_MONTHLY", "silver", "monthly"},
		{"STRIPE_PRICE_SILVER_ANNUAL", "silver", "annual"},
		{"STRIPE_PRICE_GOLD_MONTHLY", "gold", "monthly"},
		{"STRIPE_PRICE_GOLD_ANNUAL", "gold", "annual"},
	}
	for _, m := range mapping {
		if v := strings.TrimSpace(os.Getenv(m.envVar)); v != "" && v == pid {
			return m.tier, m.cycle, true
		}
	}
	return "", "", false
}

func defaultAppWebURL() string {
	if v := strings.TrimSpace(os.Getenv("APP_WEB_URL")); v != "" {
		return strings.TrimRight(v, "/")
	}
	return "http://localhost:8080"
}

// resolveSafeReturnURL validates an optional client-supplied return URL against
// APP_WEB_URL (or localhost for dev) to prevent open redirects.
func resolveSafeReturnURL(requested string) string {
	fallback := defaultAppWebURL()
	req := strings.TrimSpace(requested)
	if req == "" {
		return fallback
	}
	parsedReq, err := url.Parse(req)
	if err != nil || (parsedReq.Scheme != "http" && parsedReq.Scheme != "https") || parsedReq.Host == "" {
		return fallback
	}
	host := strings.ToLower(parsedReq.Hostname())
	if host == "localhost" || host == "127.0.0.1" {
		return stripQueryAndFragment(parsedReq)
	}
	if parsedBase, err := url.Parse(fallback); err == nil && parsedBase.Host != "" {
		if strings.EqualFold(parsedReq.Host, parsedBase.Host) {
			return stripQueryAndFragment(parsedReq)
		}
	}
	return fallback
}

func stripQueryAndFragment(u *url.URL) string {
	clone := *u
	clone.RawQuery = ""
	clone.Fragment = ""
	return clone.String()
}

type stripeAPIError struct {
	Error struct {
		Type    string `json:"type"`
		Message string `json:"message"`
		Code    string `json:"code"`
	} `json:"error"`
}

func stripeRequest(ctx context.Context, method, path string, form url.Values, out any) error {
	key := stripeSecretKey()
	if key == "" {
		return fmt.Errorf("STRIPE_SECRET_KEY is not configured")
	}

	var body io.Reader
	fullURL := stripeAPIBase + path
	if method == http.MethodGet && len(form) > 0 {
		fullURL += "?" + form.Encode()
	} else if form != nil {
		body = strings.NewReader(form.Encode())
	}

	req, err := http.NewRequestWithContext(ctx, method, fullURL, body)
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+key)
	if body != nil {
		req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	}

	resp, err := stripeHTTPClient.Do(req)
	if err != nil {
		return fmt.Errorf("stripe request failed: %w", err)
	}
	defer resp.Body.Close()

	respBytes, err := io.ReadAll(io.LimitReader(resp.Body, 2<<20))
	if err != nil {
		return fmt.Errorf("failed to read stripe response: %w", err)
	}

	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		var se stripeAPIError
		if json.Unmarshal(respBytes, &se) == nil && se.Error.Message != "" {
			return fmt.Errorf("stripe error (%d): %s", resp.StatusCode, se.Error.Message)
		}
		return fmt.Errorf("stripe error (%d)", resp.StatusCode)
	}

	if out != nil && len(respBytes) > 0 {
		if err := json.Unmarshal(respBytes, out); err != nil {
			return fmt.Errorf("failed to parse stripe response: %w", err)
		}
	}
	return nil
}

type stripeCustomer struct {
	ID string `json:"id"`
}

func stripeCreateCustomer(ctx context.Context, userID, email, name string) (string, error) {
	form := url.Values{}
	if email != "" {
		form.Set("email", email)
	}
	if name != "" {
		form.Set("name", name)
	}
	form.Set("metadata[user_id]", userID)

	var cust stripeCustomer
	if err := stripeRequest(ctx, http.MethodPost, "/v1/customers", form, &cust); err != nil {
		return "", err
	}
	return cust.ID, nil
}

type stripeCheckoutParams struct {
	UserID           string
	CustomerID       string
	PriceID          string
	Tier             string
	BillingCycle     string
	TOSVersion       string
	EligibleForTrial bool
	ReturnBaseURL    string
}

type stripeCheckoutSession struct {
	ID                string            `json:"id"`
	URL               string            `json:"url"`
	Customer          string            `json:"customer"`
	Subscription      string            `json:"subscription"`
	ClientReferenceID string            `json:"client_reference_id"`
	Metadata          map[string]string `json:"metadata"`
}

func stripeCreateCheckoutSession(ctx context.Context, p stripeCheckoutParams) (string, string, error) {
	sep := "?"
	if strings.Contains(p.ReturnBaseURL, "?") {
		sep = "&"
	}
	successURL := p.ReturnBaseURL + sep + "billing=success&session_id={CHECKOUT_SESSION_ID}"
	cancelURL := p.ReturnBaseURL + sep + "billing=canceled"

	form := url.Values{}
	form.Set("mode", "subscription")
	form.Set("customer", p.CustomerID)
	form.Set("client_reference_id", p.UserID)
	form.Set("line_items[0][price]", p.PriceID)
	form.Set("line_items[0][quantity]", "1")
	form.Set("payment_method_collection", "always")
	form.Set("allow_promotion_codes", "true")
	form.Set("success_url", successURL)
	form.Set("cancel_url", cancelURL)

	form.Set("metadata[user_id]", p.UserID)
	form.Set("metadata[tier]", p.Tier)
	form.Set("metadata[billing_cycle]", p.BillingCycle)
	if p.TOSVersion != "" {
		form.Set("metadata[tos_version]", p.TOSVersion)
	}

	form.Set("subscription_data[metadata][user_id]", p.UserID)
	form.Set("subscription_data[metadata][tier]", p.Tier)
	form.Set("subscription_data[metadata][billing_cycle]", p.BillingCycle)

	if p.EligibleForTrial {
		if days := stripeTrialDays(); days > 0 {
			form.Set("subscription_data[trial_period_days]", strconv.Itoa(days))
			form.Set("subscription_data[trial_settings][end_behavior][missing_payment_method]", "cancel")
		}
	}

	var sess stripeCheckoutSession
	if err := stripeRequest(ctx, http.MethodPost, "/v1/checkout/sessions", form, &sess); err != nil {
		return "", "", err
	}
	return sess.ID, sess.URL, nil
}

func stripeGetCheckoutSession(ctx context.Context, sessionID string) (*stripeCheckoutSession, error) {
	var sess stripeCheckoutSession
	path := "/v1/checkout/sessions/" + url.PathEscape(strings.TrimSpace(sessionID))
	if err := stripeRequest(ctx, http.MethodGet, path, nil, &sess); err != nil {
		return nil, err
	}
	return &sess, nil
}

type stripePortalSession struct {
	ID  string `json:"id"`
	URL string `json:"url"`
}

func stripeCreatePortalSession(ctx context.Context, customerID, returnURL string) (string, error) {
	form := url.Values{}
	form.Set("customer", customerID)
	form.Set("return_url", returnURL)

	var sess stripePortalSession
	if err := stripeRequest(ctx, http.MethodPost, "/v1/billing_portal/sessions", form, &sess); err != nil {
		return "", err
	}
	return sess.URL, nil
}

type stripeSubscription struct {
	ID                   string            `json:"id"`
	Customer             string            `json:"customer"`
	Status               string            `json:"status"` // trialing, active, past_due, canceled, unpaid, incomplete, incomplete_expired, paused
	CancelAtPeriodEnd    bool              `json:"cancel_at_period_end"`
	TrialEnd             int64             `json:"trial_end"`
	CurrentPeriodEnd     int64             `json:"current_period_end"`
	Metadata             map[string]string `json:"metadata"`
	DefaultPaymentMethod json.RawMessage   `json:"default_payment_method"`
	Items                struct {
		Data []struct {
			CurrentPeriodEnd int64 `json:"current_period_end"`
			Price            struct {
				ID        string `json:"id"`
				Recurring struct {
					Interval string `json:"interval"` // month, year
				} `json:"recurring"`
			} `json:"price"`
		} `json:"data"`
	} `json:"items"`
}

func (s *stripeSubscription) priceID() string {
	if len(s.Items.Data) > 0 {
		return s.Items.Data[0].Price.ID
	}
	return ""
}

func (s *stripeSubscription) interval() string {
	if len(s.Items.Data) > 0 {
		switch strings.ToLower(s.Items.Data[0].Price.Recurring.Interval) {
		case "month":
			return "monthly"
		case "year":
			return "annual"
		}
	}
	return ""
}

func (s *stripeSubscription) periodEndTime() *time.Time {
	// Stripe API 2025-03-31.basil+ stores current_period_end on subscription items.
	if s.CurrentPeriodEnd > 0 {
		t := time.Unix(s.CurrentPeriodEnd, 0).UTC()
		return &t
	}
	if len(s.Items.Data) > 0 && s.Items.Data[0].CurrentPeriodEnd > 0 {
		t := time.Unix(s.Items.Data[0].CurrentPeriodEnd, 0).UTC()
		return &t
	}
	if s.TrialEnd > 0 {
		t := time.Unix(s.TrialEnd, 0).UTC()
		return &t
	}
	return nil
}

func (s *stripeSubscription) trialEndTime() *time.Time {
	if s.TrialEnd > 0 {
		t := time.Unix(s.TrialEnd, 0).UTC()
		return &t
	}
	return nil
}

func (s *stripeSubscription) cardDetails() (brand, last4 string) {
	if len(s.DefaultPaymentMethod) == 0 {
		return "", ""
	}
	var pm struct {
		Card *struct {
			Brand string `json:"brand"`
			Last4 string `json:"last4"`
		} `json:"card"`
	}
	if err := json.Unmarshal(s.DefaultPaymentMethod, &pm); err == nil && pm.Card != nil {
		b := strings.TrimSpace(pm.Card.Brand)
		if b != "" {
			b = strings.ToUpper(b[:1]) + strings.ToLower(b[1:])
		}
		return b, strings.TrimSpace(pm.Card.Last4)
	}
	return "", ""
}

func stripeGetSubscription(ctx context.Context, subID string) (*stripeSubscription, error) {
	var sub stripeSubscription
	form := url.Values{}
	form.Set("expand[]", "default_payment_method")
	path := "/v1/subscriptions/" + url.PathEscape(strings.TrimSpace(subID))
	if err := stripeRequest(ctx, http.MethodGet, path, form, &sub); err != nil {
		return nil, err
	}
	return &sub, nil
}

func stripeUpdateCancelAtPeriodEnd(ctx context.Context, subID string, cancel bool) (*stripeSubscription, error) {
	var sub stripeSubscription
	form := url.Values{}
	form.Set("cancel_at_period_end", strconv.FormatBool(cancel))
	form.Set("expand[]", "default_payment_method")
	path := "/v1/subscriptions/" + url.PathEscape(strings.TrimSpace(subID))
	if err := stripeRequest(ctx, http.MethodPost, path, form, &sub); err != nil {
		return nil, err
	}
	return &sub, nil
}

type stripeEvent struct {
	ID   string `json:"id"`
	Type string `json:"type"`
	Data struct {
		Object json.RawMessage `json:"object"`
	} `json:"data"`
}

// stripeInvoice handles both legacy (invoice.subscription) and Basil+ (invoice.parent.subscription_details.subscription).
type stripeInvoice struct {
	ID           string `json:"id"`
	AmountPaid   int64  `json:"amount_paid"`
	Subscription string `json:"subscription"`
	Parent       *struct {
		SubscriptionDetails *struct {
			Subscription string `json:"subscription"`
		} `json:"subscription_details"`
	} `json:"parent"`
}

func (inv *stripeInvoice) subscriptionID() string {
	if strings.TrimSpace(inv.Subscription) != "" {
		return strings.TrimSpace(inv.Subscription)
	}
	if inv.Parent != nil && inv.Parent.SubscriptionDetails != nil {
		return strings.TrimSpace(inv.Parent.SubscriptionDetails.Subscription)
	}
	return ""
}

type stripeBalanceTransaction struct {
	ID string `json:"id"`
}

// stripeCreateCustomerBalanceTransaction applies a credit (negative amountCents) or debit to a Stripe customer balance.
func stripeCreateCustomerBalanceTransaction(ctx context.Context, customerID string, amountCents int64, currency, description string) (string, error) {
	form := url.Values{}
	form.Set("amount", strconv.FormatInt(amountCents, 10))
	form.Set("currency", strings.ToLower(strings.TrimSpace(currency)))
	if strings.TrimSpace(description) != "" {
		form.Set("description", strings.TrimSpace(description))
	}
	path := "/v1/customers/" + url.PathEscape(strings.TrimSpace(customerID)) + "/balance_transactions"
	var txn stripeBalanceTransaction
	if err := stripeRequest(ctx, http.MethodPost, path, form, &txn); err != nil {
		return "", err
	}
	return txn.ID, nil
}

func verifyStripeWebhookSignature(payload []byte, sigHeader, secret string, tolerance time.Duration) error {
	if strings.TrimSpace(secret) == "" {
		return fmt.Errorf("STRIPE_WEBHOOK_SECRET is not configured")
	}
	if strings.TrimSpace(sigHeader) == "" {
		return fmt.Errorf("missing Stripe-Signature header")
	}

	var timestampStr string
	var v1Sigs []string
	for _, part := range strings.Split(sigHeader, ",") {
		kv := strings.SplitN(strings.TrimSpace(part), "=", 2)
		if len(kv) != 2 {
			continue
		}
		switch kv[0] {
		case "t":
			timestampStr = kv[1]
		case "v1":
			v1Sigs = append(v1Sigs, kv[1])
		}
	}
	if timestampStr == "" || len(v1Sigs) == 0 {
		return fmt.Errorf("invalid Stripe-Signature header format")
	}

	ts, err := strconv.ParseInt(timestampStr, 10, 64)
	if err != nil {
		return fmt.Errorf("invalid Stripe-Signature timestamp")
	}
	signedAt := time.Unix(ts, 0)
	if tolerance > 0 {
		diff := time.Since(signedAt)
		if diff < -tolerance || diff > tolerance {
			return fmt.Errorf("Stripe-Signature timestamp outside tolerance window")
		}
	}

	mac := hmac.New(sha256.New, []byte(secret))
	mac.Write([]byte(timestampStr))
	mac.Write([]byte("."))
	mac.Write(payload)
	expected := mac.Sum(nil)

	for _, sigHex := range v1Sigs {
		sigBytes, err := hex.DecodeString(sigHex)
		if err != nil {
			continue
		}
		if hmac.Equal(expected, sigBytes) {
			return nil
		}
	}
	return fmt.Errorf("Stripe-Signature verification failed")
}
