# Psoriasis & Atopic Dermatitis – Dermatology Descriptive Analysis

## Overview

This program set characterises patients with a first recorded diagnosis of
**Psoriasis (Cohort 1)** or **Atopic Dermatitis (Cohort 2)** in the UK
Cegedim primary care database (accessed via Snowflake). The analysis covers
six tables and six figures, all assembled into a publication-ready Excel
workbook (`output/results.xlsx`).

**Study population:** Patients with **≥2 recorded PSO or AD diagnoses**
(index year ≥2016). The ≥2 threshold filters out incidental or single-entry
coding noise before the index event is assigned.

All Snowflake joins are executed server-side using `dbplyr` lazy tables.
Each downstream program calls `collect()` exactly once, after which all
manipulation is local. Nothing is written back to Snowflake.

---

## Program Execution Order

Run programs in sequence. `00_global.R` must be sourced first (either
explicitly or via the `source()` call at the top of each program).
Downstream programs load `.rds` files written by earlier steps rather than
re-querying Snowflake.

| # | File | Depends on | Writes |
|---|------|-----------|--------|
| 0 | `00_global.R` | *(sourced by all)* | R objects in session |
| 1 | `01_population.R` | `00_global.R` | `output/data/dx_patients.rds`, `output/data/tbl1.rds` |
| 2 | `02_demographics.R` | `dx_patients.rds` | `output/data/tbl2.rds`, `output/figures/fig2a_age_density.png`, `output/figures/fig2b_age_group_bar.png` |
| 3 | `03_treatment.R` | `dx_patients.rds` | `output/data/tbl3a.rds`, `output/data/tbl3b.rds`, `output/figures/fig3a_first_treatment.png`, `output/figures/fig3b_first_treatment_ped.png` |
| 4 | `04_referral.R` | `dx_patients.rds` | `output/data/tbl4a.rds`, `output/data/tbl4b.rds`, `output/figures/fig4a_referral.png`, `output/figures/fig4b_referral_ped.png` |
| 6 | `06_output.R` | all `.rds` + all `.png` files | `output/results.xlsx` |

---

## Cohort Definitions

| Rule | Detail |
|------|--------|
| **Study population** | Patients with ≥2 recorded PSO or AD diagnoses (index year ≥2016) |
| **Index event** | First of those ≥2 qualifying diagnoses (ICD-10 L-chapter code in `V_UK_CONTACT_DIAGNOSTICS`) |
| **Cohort 1 – Psoriasis** | Index diagnosis label contains "psoriasis" |
| **Cohort 2 – Atopic Dermatitis** | Index diagnosis label contains "atopic" or "dermatitis" (excluding labels also matching "psoriasis") |
| **Index date** | `start_date` from `V_UK_CONTACT` for the contact associated with the first qualifying diagnosis |
| **Index age** | `year(index_date) − year_of_birth` |
| **Pediatric subset** | `index_age < 18` (used in Tables 3b and 4b) |
| **Exclusions** | Labels containing "family" or " fh" are excluded from both cohorts to remove family-history codes |
| **Tie-breaking** | If a patient has two qualifying diagnoses on the same date, `row_number() == 1` within `window_order(person_id, event_date)` is applied server-side. Snowflake row order is non-deterministic in ties |

The study population is derived once in `01_population.R` and saved as
`output/data/dx_patients.rds`. Programs 03 and 04 also call
`get_dx_patients_remote()` (defined in `00_global.R`) to re-derive the
population as a lazy Snowflake tbl, enabling server-side joins to prescription
and referral tables without uploading or writing any data. The ≥2 diagnosis
filter is applied in both places to guarantee consistency.

---

## Codelist Files

### `codelist.xlsx` – Treatment (Rx) codes

Sheet `rx` defines the treatment scope for Tables 3a/3b. Columns:
`medication | class | indication | atc_code`

Loaded in `00_global.R` as `codes_rx` by joining to `V_UK_PRODUCT` on
`atc_code == product_atc_code`. All product IDs returned by this join become
the study drug scope used in program 03.

| Medication | Class | Indication | ATC Code |
|------------|-------|-----------|---------|
| Hydrocortisone | Topical corticosteroid | AD, PSO | D07AA02 |
| Betamethasone | Topical corticosteroid | AD, PSO | D07AC01 |
| Mometasone furoate | Topical corticosteroid | AD, PSO | D07AC13 |
| Clobetasol propionate | Topical corticosteroid | PSO | D07AD01 |
| Tacrolimus | Calcineurin inhibitor | AD | D11AH01 |
| Pimecrolimus | Calcineurin inhibitor | AD | D11AH02 |
| Crisaborole | PDE-4 inhibitor | AD | D11AH06 |
| Calcipotriol | Vitamin D analogue | PSO | D05AX02 |
| Calcitriol | Vitamin D analogue | PSO | D05AX03 |
| Tacalcitol | Vitamin D analogue | PSO | D05AX04 |
| **Tapinarof (Vtama)** | **AhR agonist** | **PSO, AD** | **D05AX27** |
| Tazarotene | Topical retinoid | PSO | D05AX05 |
| Coal tar | Tar preparation | PSO, chronic dermatitis | D05AA |

**Note:** Tapinarof (brand name Vtama, ATC D05AX27) is included as a topical
aryl hydrocarbon receptor agonist approved for both plaque psoriasis and
atopic dermatitis.

### `possible_referral_codes.xlsx` – Dermatology referral codes

Defines the referral code scope used in `04_referral.R`. Loaded in
`00_global.R` as the local tibble `codes_referral` and injected into
Snowflake queries as `%in% !!codes_referral$code`.

The file was produced by:

1. Querying `V_UK_CODELIST` for `list_code == "diagnostic_code"` entries
   whose labels contained "refer" and any of "dermatol", "skin", "allerg",
   or "immunol", plus all entries in `uk_referral_nhsspec_code` and
   `uk_referral_fhsaspec_code`.
2. Manual review to retain only codes directly relevant to dermatology
   referral pathways, excluding allergy/immunology, skin cancer fast-track,
   patch testing, and non-dermatology entries.

Final scope — 13 `diagnostic_code` Read codes:

| Code | Label |
|------|-------|
| INUK.3871100 | Dermatology assessment |
| INUK.8H43.00 | Dermatological referral |
| INUK.8HJD.00 | Dermatology self-referral |
| INUK.8HTu.00 | Referral to eczema clinic |
| INUK.8HVI.00 | Private referral to dermatologist |
| INUK.8Hkq.00 | Referral to community dermatology service |
| INUK.8HlJ400 | Internal practice dermatology referral |
| INUK.8T0D.00 | Referral to paediatric dermatology service |
| INUK.9N1S.00 | Seen in dermatology clinic |
| INUK.9NI0.00 | Dermatology outreach clinic |
| INUK.ZL5AB00 | Referral to dermatologist |
| INUK.ZQ35.00 | Skin assessment |
| INUK.ZQ36.00 | Skin lesion assessment |

These codes are applied in `04_referral.R` Step 1 to restrict referral events
to dermatology pathways before any other filtering.

---

## Table & Figure Descriptions

### Table 1 – Patient Funnel (`01_population.R`)

Five-row attrition table showing the study population derivation:

| Row | Description |
|-----|-------------|
| 1 | Total observable patients in the UK database (`V_UK_PERSON`) |
| 2 | Patients with ≥1 qualifying PSO or AD diagnosis (index year ≥2016) |
| 3 | Patients with ≥2 qualifying PSO or AD diagnoses (study population) |
| 3a | Cohort 1: Psoriasis |
| 3b | Cohort 2: Atopic Dermatitis |

Row 2 shows `% of total`; rows 3a/3b show `% of study population`.

---

### Table 2 – Demographics (`02_demographics.R`)

Patient-level characteristics at index diagnosis, stratified by cohort.
Column % denominators are always the total patients in that cohort.

| Section | Detail |
|---------|--------|
| **Sex** | Male / Female / Unknown — N (column %) |
| **Index Age (years)** | Mean (SD), Median [IQR], Range (Min–Max) |
| **Index Age Group** | \<18, 18–34, 35–49, 50–65, \>65 — N (column %) |
| **Year of Index Diagnosis** | N (column %) per calendar year |

**Figure 2a** – Overlaid density curves of index age by cohort, with an
embedded summary statistics table (N, Mean, SD, Median) in the upper-right.

**Figure 2b** – Side-by-side bar chart of index age group by cohort, with
column-% labels above each bar.

---

### Tables 3a / 3b – First Dermatological Treatment (`03_treatment.R`)

For each study patient, the first qualifying prescription on or after their
index diagnosis date. Treatment scope is defined by `codes_rx` (all product
IDs matching ATC codes in `codelist.xlsx` sheet "rx").

- **Table 3a** — all study patients
- **Table 3b** — pediatric patients only (index age <18)

Structure (both tables):
- One row per `medication` label, plus a "No treatment recorded" row
- Columns: one per cohort; values are N (column %), denominator = all cohort
  patients including those with no qualifying prescription
- Patients with multiple study drugs on the same date: first by
  `window_order(person_id, rx_date)` server-side

**Figure 3a** – Horizontal bar chart of first treatment frequency by cohort
(all patients). Medications ordered by total patient count (ascending);
"No treatment recorded" excluded.

**Figure 3b** – Same chart for the pediatric population.

---

### Tables 4a / 4b – Time to First Referral (`04_referral.R`)

Days from index diagnosis to first qualifying dermatology referral on or
after index date, stratified by **cohort × first treatment**.

- **Table 4a** — all study patients
- **Table 4b** — pediatric patients only (index age <18)

Structure (both tables): one row per cohort × first-treatment combination.

| Column | Detail |
|--------|--------|
| Cohort | Psoriasis / Atopic Dermatitis |
| First Treatment | Medication from `codes_rx`; "No treatment recorded" for untreated patients |
| N with referral | Count of patients with ≥1 qualifying referral |
| Referral rate | N with referral / total cohort patients (%) |
| Mean (SD), days | |
| Median [IQR], days | |
| Min, days | |
| Max, days | |

Continuous statistics use only patients who have a referral; the referral
rate denominator includes all cohort patients.

**Figure 4a** – Box + jitter plot of days to referral; x = cohort, faceted
by first treatment, colored by cohort. Restricted to treated patients.

**Figure 4b** – Same layout for the pediatric population.

---

## Output Files

```
output/
├── data/
│   ├── dx_patients.rds          – study population (one row per patient)
│   ├── tbl1.rds                 – Patient Funnel
│   ├── tbl2.rds                 – Demographics
│   ├── tbl3a.rds                – First Treatment (all patients)
│   ├── tbl3b.rds                – First Treatment (pediatric)
│   ├── tbl4a.rds                – Time to First Referral (all patients)
│   └── tbl4b.rds                – Time to First Referral (pediatric)
├── figures/
│   ├── fig2a_age_density.png
│   ├── fig2b_age_group_bar.png
│   ├── fig3a_first_treatment.png
│   ├── fig3b_first_treatment_ped.png
│   ├── fig4a_referral.png
│   └── fig4b_referral_ped.png
└── results.xlsx                 – publication-ready workbook (7 sheets)
```

### `results.xlsx` Sheet Map

| Sheet | Tab colour | Contents |
|-------|-----------|----------|
| Table 1 - Funnel | Pink | Table 1 only |
| Table 2 - Demographics | Navy | Table 2 + Figures 2a & 2b |
| Table 3a - Treatment | Green | Table 3a (all patients) + Figure 3a |
| Table 3b - Treatment Ped | Green | Table 3b (pediatric) + Figure 3b |
| Table 4a - Referral | Teal | Table 4a (all patients) + Figure 4a |
| Table 4b - Referral Ped | Teal | Table 4b (pediatric) + Figure 4b |
| Appendix - Codelist | Black | All diagnostic codes + all Rx codes with labels |

---

## Key Analytical Choices

| Decision | Choice made | Rationale |
|----------|------------|-----------|
| **Study population threshold** | ≥2 PSO or AD diagnoses | Reduces noise from single incidental coding entries |
| **Index year cutoff** | ≥ 2016 | Aligns with a period of stable Cegedim UK data coverage |
| **Cohort assignment** | First diagnosis wins; if PSO and AD on same date, row order determines cohort | Conservative — avoids splitting patients across cohorts |
| **Diagnosis classification** | Label string-matching ("psoriasis", "atopic", "dermatitis") | Pragmatic for Cegedim UK Read-coded data; ICD-10 code-range alternative noted in Verify section |
| **Family history exclusion** | Labels containing "family" or " fh" removed | Prevents over-counting prevalent disease from family history codes |
| **Pediatric definition** | index_age < 18 | Standard clinical cutoff |
| **Treatment scope** | All ATC codes in `codelist.xlsx` sheet "rx" | Codelist-driven; adding/removing a drug requires only an xlsx edit |
| **First Rx selection** | Server-side `row_number() == 1` within `window_order(person_id, rx_date)` | Single Snowflake query; avoids materialising all Rx events locally |
| **Referral scope** | 13 manually reviewed dermatology Read codes from `possible_referral_codes.xlsx` | Narrowed from an initial candidate set via label-pattern matching; allergy/immunology and skin cancer fast-track excluded |
| **Table 4 grouping** | Cohort × first treatment | Captures whether treatment status modifies time to referral |
| **Referral figure population** | Treated patients only (no treatment = NA filtered out) | Untreated patients have no meaningful treatment-axis grouping for the faceted plot |
| **Snowflake write strategy** | No data is written to Snowflake at any stage | `copy_to()` is never used; all server-side joins compose lazy tbls from existing tables |
| **≥2 filter consistency** | Applied in both `01_population.R` (local) and `get_dx_patients_remote()` (remote) | Programs 03 and 04 re-derive the population server-side; both paths must apply the same filter |

---

## Colour Palette

Applied consistently across all figures and Excel formatting:

| Role | Hex | Usage |
|------|-----|-------|
| Primary (pink) | `#e20177` | Atopic Dermatitis cohort; Sheet 1 tab; Excel header rows |
| Secondary (navy) | `#1b4198` | Psoriasis cohort; Sheet 2 tab; Excel sub-header rows |
| Success (green) | `#54b948` | Sheet 3a/3b tabs |
| Accent (teal) | `#00A3A3` | Sheet 4a/4b tabs |
| Black | `#000000` | Appendix tab; borders, axis lines |

---

## Data Sources

All data accessed via Snowflake (`ORD_IDTM` database, `ORD_CEGEDIM_PUB`
schema, `ORD_IDMT_WH` warehouse).

| R object | Snowflake table | Notes |
|----------|----------------|-------|
| `person` | `V_UK_PERSON` | |
| `contact` | `V_UK_CONTACT` | |
| `contact_diagnostics` | `V_UK_CONTACT_DIAGNOSTICS` | |
| `referral` | `V_UK_UK_REFERRAL` | Unusual double-`UK` name is correct |
| `prescription` | `V_UK_CONTACT_PRESCRIPTIONS` | Name unverified — see Verify section |
| `product` | `V_UK_PRODUCT` | |
| `codelist` | `V_UK_CODELIST` | |

Credentials are loaded from
`/organon/projects/or_analytics/irvinery/snowflake_passkey.Renviron`.
This file must exist on the execution machine and is **not** committed to
source control.

Admin columns (`job_id`, `created_date`, `updated_date`, `status_code`) are
dropped from all lazy table references by the `.drop_admin()` helper in
`00_global.R`.

---

## Items to Verify Before Running

1. **Prescription table name** – `V_UK_CONTACT_PRESCRIPTIONS` is assumed.
   Verify against `uk-dictionary.xlsx`; the actual table may be named
   differently or prescriptions may be a filtered subset of `V_UK_CONTACT`.

2. **Prescription join key** – The prescription lazy tbl is right-joined to
   `contact` on `contact_id` to attach `person_id` and `start_date`. Verify
   that `contact_id` is the correct join key in the prescription table.

3. **Referral date column** – `event_date` is assumed in `V_UK_UK_REFERRAL`
   (`04_referral.R` Step 1). If the column is named `start_date`,
   `referral_date`, or similar, update the `select()` accordingly.

4. **Sex / gender column** – `gender_code` is assumed in `V_UK_PERSON`,
   coded as `"M"` / `"F"` (also handles `"MALE"` / `"FEMALE"` / `"1"` /
   `"2"`). Verify column name and value coding in `uk-dictionary.xlsx`.

5. **Diagnosis classification** – PSO vs AD is determined by label
   string-matching. If ICD-10 code-range logic is preferred (e.g., L40.x =
   PSO, L20.x = AD), replace `str_detect(tolower(label), ...)` with
   `str_detect(code_group, "^L40")` / `"^L20"` in `00_global.R` Steps 5b
   and 5c.

---

## Package Dependencies

```r
tidyverse, readxl, dbplyr, janitor, glue, openxlsx, DBI,
gt, writexl, gridExtra, scales, ggalluvial
```

Install all at once:
```r
install.packages(c(
  "tidyverse", "readxl", "dbplyr", "janitor", "glue",
  "openxlsx", "DBI", "gt", "writexl", "gridExtra", "scales",
  "ggalluvial"
))
```

Snowflake ODBC connectivity also requires:
```r
install.packages("odbc")
```
and a configured Snowflake ODBC driver on the host machine.
