package main

import (
	"context"
	"encoding/json"
	"log"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

type DogQuickLookProfile struct {
	DogID                    string   `json:"dog_id"`
	IsAltered                bool     `json:"is_altered"`
	PrimaryVetName           string   `json:"primary_vet_name"`
	PrimaryVetPhone          string   `json:"primary_vet_phone"`
	EmergencyVetInfo         string   `json:"emergency_vet_info"`
	AllergiesMeds            string   `json:"allergies_meds"`
	LatestWeightLbs          *float64 `json:"latest_weight_lbs"`
	PetInsuranceProvider     string   `json:"pet_insurance_provider"`
	PetInsurancePolicyNumber string   `json:"pet_insurance_policy_number"`
	PetInsurancePhone        string   `json:"pet_insurance_phone"`
	PetInsuranceRenewalDate  string   `json:"pet_insurance_renewal_date"`
	PetInsuranceNotes        string   `json:"pet_insurance_notes"`
	TemperamentPeople        string   `json:"temperament_people"`
	TemperamentChildren      string   `json:"temperament_children"`
	TemperamentDogs          string   `json:"temperament_dogs"`
	TemperamentOtherAnimals  string   `json:"temperament_other_animals"`
	TemperamentHandlingFlags []string `json:"temperament_handling_flags"`
	TemperamentNotes         string   `json:"temperament_notes"`
}

var (
	memQuickLookMu sync.RWMutex
	memQuickLook   = map[string]DogQuickLookProfile{}
)

func defaultQuickLook(dogID string) DogQuickLookProfile {
	return DogQuickLookProfile{
		DogID:                    dogID,
		TemperamentPeople:        "unknown",
		TemperamentChildren:      "unknown",
		TemperamentDogs:          "unknown",
		TemperamentOtherAnimals:  "unknown",
		TemperamentHandlingFlags: []string{},
	}
}

func normalizeQuickLook(p *DogQuickLookProfile) {
	p.PrimaryVetName = strings.TrimSpace(p.PrimaryVetName)
	p.PrimaryVetPhone = strings.TrimSpace(p.PrimaryVetPhone)
	p.EmergencyVetInfo = strings.TrimSpace(p.EmergencyVetInfo)
	p.AllergiesMeds = strings.TrimSpace(p.AllergiesMeds)
	if p.LatestWeightLbs != nil && *p.LatestWeightLbs <= 0 {
		p.LatestWeightLbs = nil
	}
	p.PetInsuranceProvider = strings.TrimSpace(p.PetInsuranceProvider)
	p.PetInsurancePolicyNumber = strings.TrimSpace(p.PetInsurancePolicyNumber)
	p.PetInsurancePhone = strings.TrimSpace(p.PetInsurancePhone)
	p.PetInsuranceRenewalDate = strings.TrimSpace(p.PetInsuranceRenewalDate)
	if len(p.PetInsuranceRenewalDate) >= 10 {
		p.PetInsuranceRenewalDate = p.PetInsuranceRenewalDate[:10]
	}
	if p.PetInsuranceRenewalDate != "" {
		if _, err := time.Parse("2006-01-02", p.PetInsuranceRenewalDate); err != nil {
			p.PetInsuranceRenewalDate = ""
		}
	}
	p.PetInsuranceNotes = strings.TrimSpace(p.PetInsuranceNotes)

	normTemp := func(v string) string {
		s := strings.ToLower(strings.TrimSpace(v))
		if s == "" {
			return "unknown"
		}
		return s
	}
	p.TemperamentPeople = normTemp(p.TemperamentPeople)
	p.TemperamentChildren = normTemp(p.TemperamentChildren)
	p.TemperamentDogs = normTemp(p.TemperamentDogs)
	p.TemperamentOtherAnimals = normTemp(p.TemperamentOtherAnimals)

	cleanFlags := make([]string, 0, len(p.TemperamentHandlingFlags))
	seen := map[string]bool{}
	for _, f := range p.TemperamentHandlingFlags {
		s := strings.TrimSpace(f)
		if s != "" && !seen[strings.ToLower(s)] {
			seen[strings.ToLower(s)] = true
			cleanFlags = append(cleanFlags, s)
		}
	}
	p.TemperamentHandlingFlags = cleanFlags
	p.TemperamentNotes = strings.TrimSpace(p.TemperamentNotes)
}

func registerDogQuickLookRoutes(mux *http.ServeMux, repo *db.Repository) {
	if repo != nil && repo.Pool() != nil {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		if _, err := repo.Pool().Exec(ctx, `
			ALTER TABLE dogs
				ADD COLUMN IF NOT EXISTS is_altered BOOLEAN NOT NULL DEFAULT FALSE,
				ADD COLUMN IF NOT EXISTS primary_vet_name TEXT NOT NULL DEFAULT '',
				ADD COLUMN IF NOT EXISTS primary_vet_phone TEXT NOT NULL DEFAULT '',
				ADD COLUMN IF NOT EXISTS emergency_vet_info TEXT NOT NULL DEFAULT '',
				ADD COLUMN IF NOT EXISTS allergies_meds TEXT NOT NULL DEFAULT '',
				ADD COLUMN IF NOT EXISTS latest_weight_lbs NUMERIC(5,2),
				ADD COLUMN IF NOT EXISTS pet_insurance_provider TEXT NOT NULL DEFAULT '',
				ADD COLUMN IF NOT EXISTS pet_insurance_policy_number TEXT NOT NULL DEFAULT '',
				ADD COLUMN IF NOT EXISTS pet_insurance_phone TEXT NOT NULL DEFAULT '',
				ADD COLUMN IF NOT EXISTS pet_insurance_renewal_date DATE,
				ADD COLUMN IF NOT EXISTS pet_insurance_notes TEXT NOT NULL DEFAULT '',
				ADD COLUMN IF NOT EXISTS temperament_people TEXT NOT NULL DEFAULT 'unknown',
				ADD COLUMN IF NOT EXISTS temperament_children TEXT NOT NULL DEFAULT 'unknown',
				ADD COLUMN IF NOT EXISTS temperament_dogs TEXT NOT NULL DEFAULT 'unknown',
				ADD COLUMN IF NOT EXISTS temperament_other_animals TEXT NOT NULL DEFAULT 'unknown',
				ADD COLUMN IF NOT EXISTS temperament_handling_flags TEXT[] NOT NULL DEFAULT '{}'::text[],
				ADD COLUMN IF NOT EXISTS temperament_notes TEXT NOT NULL DEFAULT '';
		`); err != nil {
			log.Printf("Warning: could not ensure quick look columns: %v", err)
		}
		cancel()
	}

	// GET /api/v1/dogs/{id}/quick-look
	mux.HandleFunc("GET /api/v1/dogs/{id}/quick-look", func(w http.ResponseWriter, r *http.Request) {
		userID, err := extractVerifiedUserID(r)
		if err != nil {
			writeBillingError(w, http.StatusUnauthorized, "unauthorized")
			return
		}
		dogID := strings.TrimSpace(r.PathValue("id"))
		if dogID == "" {
			writeBillingError(w, http.StatusBadRequest, "missing dog id")
			return
		}

		if repo != nil && repo.Pool() != nil {
			p := defaultQuickLook(dogID)
			var flags []string
			err := repo.Pool().QueryRow(r.Context(), `
				SELECT
					COALESCE(d.is_altered, FALSE),
					COALESCE(d.primary_vet_name, ''),
					COALESCE(d.primary_vet_phone, ''),
					COALESCE(d.emergency_vet_info, ''),
					COALESCE(d.allergies_meds, ''),
					d.latest_weight_lbs::float8,
					COALESCE(d.pet_insurance_provider, ''),
					COALESCE(d.pet_insurance_policy_number, ''),
					COALESCE(d.pet_insurance_phone, ''),
					COALESCE(LEFT(d.pet_insurance_renewal_date::text, 10), ''),
					COALESCE(d.pet_insurance_notes, ''),
					COALESCE(d.temperament_people, 'unknown'),
					COALESCE(d.temperament_children, 'unknown'),
					COALESCE(d.temperament_dogs, 'unknown'),
					COALESCE(d.temperament_other_animals, 'unknown'),
					COALESCE(d.temperament_handling_flags, '{}'::text[]),
					COALESCE(d.temperament_notes, '')
				FROM dogs d
				JOIN dog_access da ON da.dog_id = d.id
				WHERE d.id = $1::uuid AND da.user_id = $2::uuid
			`, dogID, userID).Scan(
				&p.IsAltered,
				&p.PrimaryVetName,
				&p.PrimaryVetPhone,
				&p.EmergencyVetInfo,
				&p.AllergiesMeds,
				&p.LatestWeightLbs,
				&p.PetInsuranceProvider,
				&p.PetInsurancePolicyNumber,
				&p.PetInsurancePhone,
				&p.PetInsuranceRenewalDate,
				&p.PetInsuranceNotes,
				&p.TemperamentPeople,
				&p.TemperamentChildren,
				&p.TemperamentDogs,
				&p.TemperamentOtherAnimals,
				&flags,
				&p.TemperamentNotes,
			)
			if err != nil {
				writeBillingError(w, http.StatusNotFound, "dog not found or unauthorized")
				return
			}
			if flags == nil {
				flags = []string{}
			}
			p.TemperamentHandlingFlags = flags
			writeBillingJSON(w, http.StatusOK, p)
			return
		}

		memQuickLookMu.RLock()
		p, ok := memQuickLook[dogID]
		memQuickLookMu.RUnlock()
		if !ok {
			p = defaultQuickLook(dogID)
		}
		writeBillingJSON(w, http.StatusOK, p)
	})

	// PUT /api/v1/dogs/{id}/quick-look
	mux.HandleFunc("PUT /api/v1/dogs/{id}/quick-look", func(w http.ResponseWriter, r *http.Request) {
		userID, err := extractVerifiedUserID(r)
		if err != nil {
			writeBillingError(w, http.StatusUnauthorized, "unauthorized")
			return
		}
		dogID := strings.TrimSpace(r.PathValue("id"))
		if dogID == "" {
			writeBillingError(w, http.StatusBadRequest, "missing dog id")
			return
		}

		var p DogQuickLookProfile
		if err := json.NewDecoder(r.Body).Decode(&p); err != nil {
			writeBillingError(w, http.StatusBadRequest, "invalid quick look payload")
			return
		}
		p.DogID = dogID
		normalizeQuickLook(&p)

		if repo != nil && repo.Pool() != nil {
			tag, err := repo.Pool().Exec(r.Context(), `
				UPDATE dogs
				SET
					is_altered = $1,
					primary_vet_name = $2,
					primary_vet_phone = $3,
					emergency_vet_info = $4,
					allergies_meds = $5,
					latest_weight_lbs = $6,
					pet_insurance_provider = $7,
					pet_insurance_policy_number = $8,
					pet_insurance_phone = $9,
					pet_insurance_renewal_date = NULLIF($10, '')::date,
					pet_insurance_notes = $11,
					temperament_people = $12,
					temperament_children = $13,
					temperament_dogs = $14,
					temperament_other_animals = $15,
					temperament_handling_flags = $16::text[],
					temperament_notes = $17,
					updated_at = NOW()
				WHERE id = $18::uuid
				  AND EXISTS (
					SELECT 1 FROM dog_access
					WHERE dog_id = $18::uuid AND user_id = $19::uuid AND role IN ('owner', 'co_owner')
				  )
			`,
				p.IsAltered,
				p.PrimaryVetName,
				p.PrimaryVetPhone,
				p.EmergencyVetInfo,
				p.AllergiesMeds,
				p.LatestWeightLbs,
				p.PetInsuranceProvider,
				p.PetInsurancePolicyNumber,
				p.PetInsurancePhone,
				p.PetInsuranceRenewalDate,
				p.PetInsuranceNotes,
				p.TemperamentPeople,
				p.TemperamentChildren,
				p.TemperamentDogs,
				p.TemperamentOtherAnimals,
				p.TemperamentHandlingFlags,
				p.TemperamentNotes,
				dogID,
				userID,
			)
			if err != nil {
				writeBillingError(w, http.StatusInternalServerError, "failed to save quick look profile: "+err.Error())
				return
			}
			if tag.RowsAffected() == 0 {
				writeBillingError(w, http.StatusNotFound, "dog not found or unauthorized")
				return
			}
			writeBillingJSON(w, http.StatusOK, p)
			return
		}

		memQuickLookMu.Lock()
		memQuickLook[dogID] = p
		memQuickLookMu.Unlock()
		writeBillingJSON(w, http.StatusOK, p)
	})
}
