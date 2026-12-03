package mailer

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/smtp"
	"os"
	"strings"
	"time"
)

// IsConfigured returns true if either Resend or SMTP credentials are set in .env
func IsConfigured() bool {
	return strings.TrimSpace(os.Getenv("RESEND_API_KEY")) != "" ||
		strings.TrimSpace(os.Getenv("SMTP_HOST")) != ""
}

// SendPasswordResetCode sends a 6-digit password reset code via Resend (preferred) or SMTP.
func SendPasswordResetCode(toEmail, code string) error {
	subject := "Title Quest — Your Password Reset Code"
	plainBody := fmt.Sprintf(
		"Your Title Quest password reset code is: %s\n\nThis code expires in 15 minutes.\nIf you did not request a password reset, you can safely ignore this email.",
		code,
	)
	htmlBody := fmt.Sprintf(`
		<div style="font-family: Arial, sans-serif; max-width: 480px; margin: 0 auto; padding: 24px; border: 1px solid #e2e8f0; border-radius: 12px;">
			<h2 style="color: #1e3a8a; margin-top: 0;">Title Quest Password Reset</h2>
			<p style="color: #334155; font-size: 15px;">Enter this 6-digit code in the app to reset your password:</p>
			<div style="background: #f1f5f9; padding: 16px; text-align: center; border-radius: 8px; margin: 20px 0;">
				<span style="font-size: 32px; font-weight: bold; letter-spacing: 6px; color: #0f172a;">%s</span>
			</div>
			<p style="color: #64748b; font-size: 13px;">This code expires in 15 minutes. If you didn't request this, you can safely ignore this email.</p>
		</div>
	`, code)

	if apiKey := strings.TrimSpace(os.Getenv("RESEND_API_KEY")); apiKey != "" {
		return sendViaResend(apiKey, toEmail, subject, htmlBody, plainBody)
	}
	if smtpHost := strings.TrimSpace(os.Getenv("SMTP_HOST")); smtpHost != "" {
		return sendViaSMTP(smtpHost, toEmail, subject, plainBody)
	}
	return fmt.Errorf("no email provider configured")
}

func sendViaResend(apiKey, toEmail, subject, htmlBody, plainBody string) error {
	from := strings.TrimSpace(os.Getenv("MAIL_FROM"))
	if from == "" {
		// Resend's built-in testing sender (works for sending to your own Resend account email before verifying a domain)
		from = "Title Quest <onboarding@resend.dev>"
	}

	payload := map[string]any{
		"from":    from,
		"to":      []string{toEmail},
		"subject": subject,
		"html":    htmlBody,
		"text":    plainBody,
	}
	bodyBytes, err := json.Marshal(payload)
	if err != nil {
		return err
	}

	req, err := http.NewRequest("POST", "https://api.resend.com/emails", bytes.NewReader(bodyBytes))
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+apiKey)
	req.Header.Set("Content-Type", "application/json")

	client := &http.Client{Timeout: 10 * time.Second}
	resp, err := client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()

	if resp.StatusCode >= 300 {
		respBytes, _ := io.ReadAll(resp.Body)
		return fmt.Errorf("resend API error (%d): %s", resp.StatusCode, string(respBytes))
	}
	return nil
}

func sendViaSMTP(host, toEmail, subject, plainBody string) error {
	port := strings.TrimSpace(os.Getenv("SMTP_PORT"))
	if port == "" {
		port = "587"
	}
	user := strings.TrimSpace(os.Getenv("SMTP_USER"))
	pass := strings.TrimSpace(os.Getenv("SMTP_PASS"))
	from := strings.TrimSpace(os.Getenv("MAIL_FROM"))
	if from == "" {
		from = user
	}

	msg := strings.Join([]string{
		"From: " + from,
		"To: " + toEmail,
		"Subject: " + subject,
		"MIME-Version: 1.0",
		"Content-Type: text/plain; charset=UTF-8",
		"",
		plainBody,
	}, "\r\n")

	auth := smtp.PlainAuth("", user, pass, host)
	return smtp.SendMail(host+":"+port, auth, from, []string{toEmail}, []byte(msg))
}