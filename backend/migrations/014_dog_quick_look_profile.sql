-- 014_dog_quick_look_profile.sql
-- Adds Quick Look health, altered status, pet insurance, vet/emergency, and temperament safety fields to dogs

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