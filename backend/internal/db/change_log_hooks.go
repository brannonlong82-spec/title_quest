package db

import (
"context"
"strings"
)

type dogFieldSpec struct {
name     string
label    string
category string
oldVal   string
newVal   string
}

func (r *Repository) logDogFieldDiffs(
ctx context.Context,
userID string,
dogID string,
actionType string,
sourceSystem string,
sourceReference string,
specs []dogFieldSpec,
) {
if r == nil || strings.TrimSpace(dogID) == "" {
return
}
sys := strings.TrimSpace(sourceSystem)
if sys == "" {
if actionType == "created" || actionType == "updated" {
sys = "manual"
} else {
sys = "ocr_import"
}
}
ref := strings.TrimSpace(sourceReference)

for _, sp := range specs {
oldV := strings.TrimSpace(sp.oldVal)
newV := strings.TrimSpace(sp.newVal)
if oldV == newV {
continue
}
if actionType == "created" && newV == "" {
continue
}
_ = r.RecordDogChange(ctx, DogChangeLogEntry{
DogID:           dogID,
ChangedByUserID: strings.TrimSpace(userID),
ChangedByLabel:  "user",
ActionType:      actionType,
Category:        sp.category,
FieldName:       sp.name,
FieldLabel:      sp.label,
OldValue:        oldV,
NewValue:        newV,
SourceSystem:    sys,
SourceReference: ref,
})
}
}

func (r *Repository) getDogSnapshotForUser(ctx context.Context, userID, dogID string) (DogRecord, bool) {
var d DogRecord
if r == nil || r.pool == nil {
return d, false
}
err := r.pool.QueryRow(ctx, `
SELECT
d.id::text,
d.call_name,
d.registered_name,
COALESCE(d.akc_number, ''),
COALESCE(d.microchip_number, ''),
d.breed,
COALESCE(LEFT(d.date_of_birth::text, 10), ''),
COALESCE(d.dob_estimated, FALSE),
COALESCE(d.sex, 'F'),
COALESCE(d.jump_height_inches, 0),
COALESCE(d.sire_name, ''),
COALESCE(d.dam_name, ''),
COALESCE(d.breeder_name, ''),
COALESCE(d.ofa_url, ''),
COALESCE(d.socials->>'instagram', ''),
COALESCE(d.active_sport, 'conformation'),
COALESCE(d.target_code, 'CH'),
COALESCE(d.target_name, 'Champion'),
COALESCE(d.required_count, 15)
FROM dogs d
JOIN dog_access da ON da.dog_id = d.id
WHERE d.id = $1::uuid AND da.user_id = $2::uuid
`, dogID, userID).Scan(
&d.ID, &d.CallName, &d.RegisteredName, &d.AKCNumber, &d.MicrochipNumber,
&d.Breed, &d.DateOfBirth, &d.DOBEstimated, &d.Sex, &d.JumpHeight, &d.SireName, &d.DamName, &d.BreederName,
&d.OFAUrl, &d.SocialHandle, &d.ActiveSport, &d.TargetCode, &d.TargetName, &d.RequiredCount,
)
if err != nil {
return DogRecord{}, false
}
return d, true
}

func buildDogFieldSpecs(oldD *DogRecord, newD DogRecord) []dogFieldSpec {
var o DogRecord
if oldD != nil {
o = *oldD
}
oldEst := "false"
if o.DOBEstimated {
oldEst = "true"
}
newEst := "false"
if newD.DOBEstimated {
newEst = "true"
}

return []dogFieldSpec{
{name: "call_name", label: "Call Name", category: "identification", oldVal: o.CallName, newVal: newD.CallName},
{name: "registered_name", label: "Registered Name", category: "identification", oldVal: o.RegisteredName, newVal: newD.RegisteredName},
{name: "breed", label: "Breed", category: "identification", oldVal: o.Breed, newVal: newD.Breed},
{name: "sex", label: "Sex", category: "identification", oldVal: o.Sex, newVal: newD.Sex},
{name: "date_of_birth", label: "Date of Birth", category: "identification", oldVal: o.DateOfBirth, newVal: newD.DateOfBirth},
{name: "dob_estimated", label: "Estimated DOB", category: "identification", oldVal: oldEst, newVal: newEst},
{name: "akc_number", label: "AKC / Registry #", category: "identification", oldVal: o.AKCNumber, newVal: newD.AKCNumber},
{name: "microchip_number", label: "Microchip #", category: "identification", oldVal: o.MicrochipNumber, newVal: newD.MicrochipNumber},
{name: "social_handle", label: "Social Handle", category: "identification", oldVal: o.SocialHandle, newVal: newD.SocialHandle},
{name: "ofa_url", label: "OFA URL", category: "health", oldVal: o.OFAUrl, newVal: newD.OFAUrl},
{name: "sire_name", label: "Sire", category: "pedigree", oldVal: o.SireName, newVal: newD.SireName},
{name: "dam_name", label: "Dam", category: "pedigree", oldVal: o.DamName, newVal: newD.DamName},
{name: "breeder_name", label: "Breeder", category: "pedigree", oldVal: o.BreederName, newVal: newD.BreederName},
{name: "active_sport", label: "Active Sport", category: "titles", oldVal: o.ActiveSport, newVal: newD.ActiveSport},
{name: "target_code", label: "Target Title Code", category: "titles", oldVal: o.TargetCode, newVal: newD.TargetCode},
{name: "target_name", label: "Target Title Name", category: "titles", oldVal: o.TargetName, newVal: newD.TargetName},
}
}