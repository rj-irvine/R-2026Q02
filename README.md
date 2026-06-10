# Psoriasis & Atopic Dermatitis – Dermatology Descriptive Analysis

## Overview

This program set characterises patients with a first recorded diagnosis of
**Psoriasis (Cohort 1)** or **Atopic Dermatitis (Cohort 2)** in the UK
Cegedim primary care database (accessed via Snowflake). The analysis covers
five tables and four figures, all assembled into a publication-ready Excel
workbook (`output/results.xlsx`).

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
| 3 | `03_treatment.R` | `dx_patients.rds` | `output/data/tbl3.rds`, `output/figures/fig3_first_treatment.png` |
| 4 | `04_referral.R` | `dx_patients.rds` | `output/data/tbl4.rds` |
| 5 | `05_vtama_switching.R` | `dx_patients.rds` | `output/data/tbl5.rds`, `output/figures/fig5_vtama_sankey.png` |
| 6 | `06_output.R` | all `.rds` + all `.png` files | `output/results.xlsx` |

---

## Cohort Definitions

| Rule | Detail |
|------|--------|
| **Index event** | First recorded diagnosis with a Psoriasis or Atopic Dermatitis code (ICD-10 L-chapter) in `V_UK_CONTACT_DIAGNOSTICS`, with event year ≥ 2016 |
| **Cohort 1 – Psoriasis** | Index diagnosis label contains "psoriasis" |
| **Cohort 2 – Atopic Dermatitis** | Index diagnosis label contains "atopic" or "dermatitis" (excluding labels also matching "psoriasis") |
| **Index date** | `start_date` from `V_UK_CONTACT` for the contact associated with the first qualifying diagnosis |
| **Index age** | `year(index_date) − year_of_birth` |
| **Exclusions** | Labels containing "family" or " fh" are excluded from both cohorts to remove family-history codes |
| **Tie-breaking** | If a patient has two qualifying diagnoses on the same date, `row_number() == 1` within `window_order(person_id, event_date)` is applied server-side. Snowflake row order is non-deterministic in ties — flag for review if this occurs frequently |

The study population is derived once in `01_population.R` and saved as
`output/data/dx_patients.rds`. Programs 03–05 also call
`get_dx_patients_remote()` (defined in `00_global.R`) to re-derive the
population as a lazy Snowflake tbl, enabling server-side joins to prescription
and referral tables without uploading or writing any data.

---

## Codelist Files

### `codelist.xlsx` – Treatment (Rx) codes

Sheet `rx` defines the treatment scope for Table 3. Columns:
`medication | class | indication | atc_code`

Loaded in `00_global.R` as `codes_rx` by joining to `V_UK_PRODUCT` on
`atc_code == product_atc_code`. All product IDs returned by this join become
the study drug scope used in programs 03 and 05.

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

**Note:** Tapinarof (brand name Vtama, ATC D05AX27) was added to the scope
as a topical aryl hydrocarbon receptor agonist approved for both plaque
psoriasis and atopic dermatitis.

### `possible_referral_codes.xlsx` – Dermatology referral codes

Defines the referral scope used to construct `referral_codes_lazy` in
`00_global.R`. The file was produced by:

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

`referral_codes_lazy` is a lazy Snowflake tbl filtered to these 13 codes
via an `%in%` injection. A local copy (`codes_referral`) is also available
for label joins after `collect()`.

> **Pending:** `04_referral.R` currently captures all referral records on or
> after index date. The `referral_codes_lazy` object is defined but not yet
> wired into that program. Before running, decide whether Table 4 should
> reflect all referrals or dermatology referrals only, and update the
> `ref_events` query in `04_referral.R` Step 1 accordingly.

---

## Table & Figure Descriptions

### Table 1 – Patient Funnel (`01_population.R`)

Four-row attrition table showing the study population derivation:

1. Total observable patients in the UK database (`V_UK_PERSON`)
2. Patients with ≥1 qualifying PSO or AD diagnosis (index year ≥2016)
   - 2a. Cohort 1: Psoriasis
   - 2b. Cohort 2: Atopic Dermatitis

Percentages shown as % of total population (row 2) and % of the diagnosed
population (rows 2a–2b).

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
embedded summary statistics table (N, Mean, SD, Median) in the top-right.

**Figure 2b** – Side-by-side bar chart of index age group by cohort, with
column-% labels above each bar.

---

### Table 3 – First Dermatological Treatment (`03_treatment.R`)

For each study patient, the first qualifying prescription on or after their
index diagnosis date. Treatment scope is defined by `codes_rx` (all product
IDs matching ATC codes in `codelist.xlsx` sheet "rx").

- One row per `medication` label, plus a "No treatment recorded" row
- Values: N (column %), where the denominator is all cohort patients
  (including those with no qualifying prescription)
- Patients with multiple study drugs on the same date: the first by
  `window_order(person_id, rx_date)` server-side is taken — Snowflake row
  order is non-deterministic in ties

**Figure 3** – Horizontal bar chart of first treatment frequency by cohort.
Medications ordered by total patient count (ascending). "No treatment
recorded" excluded from the figure.

---

### Table 4 – Time to First Referral (`04_referral.R`)

Days from index diagnosis to first referral record in `V_UK_UK_REFERRAL` on
or after index date. Stratified by cohort.

Statistics reported: N with referral, referral rate (% of cohort), Mean (SD),
Median [IQR], Min, Max — all in days.

Patients without any referral on record are excluded from the continuous
statistics but are the denominator for the referral rate.

> **Note:** The referral scope (all referrals vs. dermatology only) is
> governed by whether `referral_codes_lazy` is applied in the query.
> See *Pending* note in the Codelist Files section above.

---

### Table 5 – Time to Switch to Tapinarof / Vtama (`05_vtama_switching.R`)

Among study patients who received Tapinarof (Vtama, ATC D05AX27), this table
characterises those who **switched** from a prior study drug.

**Switcher definition:** A patient is a switcher if they have:
- ≥1 Vtama prescription on or after their index date, **AND**
- ≥1 non-Vtama study drug prescription on or after their index date whose
  date **strictly precedes** their first Vtama prescription

**Time to switch:** First Vtama Rx date − first non-Vtama Rx date, expressed
in months (1 month = 30.44 days).

**Denominator for %:** All patients with ≥1 Vtama Rx in that cohort,
including those who started on Vtama without a prior study drug.

Table structure: one row per prior drug plus an "All prior treatments" total
row; columns for Psoriasis, Atopic Dermatitis, and Overall. Each cell shows:
`N (column %) / Median [IQR] months`

**Figure 5 – Alluvial (Sankey) diagram:** Visualises the switching flows for
the switcher population only.

- Left stratum: prior treatment drug
- Right stratum: cohort (Psoriasis / Atopic Dermatitis)
- Flow width: number of patients
- Flow colour: cohort, using the established study palette (navy = PSO,
  pink = AD)
- Built with `ggalluvial`

**Key analytical choice:** All study-drug prescriptions (not just first) are
collected in a single server-side query, then switching logic is applied
locally. This avoids multiple Snowflake round-trips while keeping the
collect() volume bounded to study patients × study drugs.

---

## Output Files

```
output/
├── data/
│   ├── dx_patients.rds          – study population (one row per patient)
│   ├── tbl1.rds                 – Patient Funnel
│   ├── tbl2.rds                 – Demographics
│   ├── tbl3.rds                 – First Treatment
│   ├── tbl4.rds                 – Time to First Referral
│   └── tbl5.rds                 – Time to Vtama Switch
├── figures/
│   ├── fig2a_age_density.png
│   ├── fig2b_age_group_bar.png
│   ├── fig3_first_treatment.png
│   └── fig5_vtama_sankey.png
└── results.xlsx                 – publication-ready workbook (6 sheets)
```

### `results.xlsx` Sheet Map

| Sheet | Contents |
|-------|----------|
| Table 1 - Funnel | Table 1 only |
| Table 2 - Demographics | Table 2 + Figures 2a & 2b |
| Table 3 - Treatment | Table 3 + Figure 3 |
| Table 4 - Referral | Table 4 only |
| Table 5 - Vtama Switch | Table 5 + Figure 5 |
| Appendix - Codelist | All diagnostic codes + all Rx codes with labels |

---

## Key Analytical Choices

| Decision | Choice made | Rationale |
|----------|------------|-----------|
| **Index year cutoff** | ≥ 2016 | Aligns with a period of stable Cegedim UK data coverage |
| **Cohort assignment** | First diagnosis wins; if PSO and AD on same date, row order determines cohort | Conservative — avoids splitting patients across cohorts |
| **Diagnosis classification** | Label string-matching ("psoriasis", "atopic", "dermatitis") | Pragmatic for Cegedim UK Read-coded data; ICD-10 code-range alternative noted in Verify section |
| **Family history exclusion** | Labels containing "family" or " fh" removed | Prevents over-counting prevalent disease from family history codes |
| **Treatment scope** | All ATC codes in `codelist.xlsx` sheet "rx" | Codelist-driven; adding/removing a drug requires only an xlsx edit |
| **First Rx selection** | Server-side `row_number() == 1` within `window_order(person_id, rx_date)` | Single Snowflake query; avoids materialising all Rx events locally |
| **Referral scope** | 13 manually reviewed dermatology Read codes from `possible_referral_codes.xlsx` | Narrowed from an initial candidate set via label-pattern matching; allergy/immunology and skin cancer fast-track excluded |
| **Vtama switcher definition** | Prior non-Vtama study Rx date strictly less than first Vtama Rx date | "Switching" requires an established prior treatment; same-day initiations are not counted as switches |
| **Vtama time-to-switch** | Calendar days between first prior Rx and first Vtama Rx, converted to months (÷ 30.44) | Days are exact; months aid clinical interpretability |
| **Vtama % denominator** | All patients with ≥1 Vtama Rx (including Vtama-naive starters) | Ensures switcher % + naive starter % sums to 100% within each cohort |
| **Snowflake write strategy** | No data is written to Snowflake at any stage | `copy_to()` is never used; all server-side joins compose lazy tbls from existing tables |

---

## Colour Palette

Applied consistently across all figures and Excel formatting:

| Role | Hex | Usage |
|------|-----|-------|
| Primary (pink) | `#e20177` | Atopic Dermatitis cohort; Excel header rows |
| Secondary (navy) | `#1b4198` | Psoriasis cohort; Excel sub-header rows |
| Success (green) | `#54b948` | Positive highlights |
| Accent (teal) | `#00A3A3` | Neutral / reference elements; Table 4 & 5 sheet tabs |
| Black | `#000000` | Borders, axis lines |

---

## Data Sources

All data accessed via Snowflake (`ORD_IDTM` database, `ORD_CEGEDIM_PUB`
schema, `ORD_IDMT_WH` warehouse).

| R object | Snowflake table | Notes |
|----------|----------------|-------|
| `person` | `V_UK_PERSON` | |
| `contact` | `V_UK_CONTACT` | |
| `contact_diagnostics` | `V_UK_CONTACT_DIAGNOSTICS` | |
| `referral` | `V_UK_UK_REFERRAL` | |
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

4. **Referral scope in `04_referral.R`** – Currently captures *all* referrals
   on/after index date. To restrict to the 13 dermatology codes in
   `possible_referral_codes.xlsx`, join `ref_events` to `referral_codes_lazy`
   (defined in `00_global.R`) on the referral's diagnostic/specialty code
   column. Confirm the column name in `uk-dictionary.xlsx`.

5. **Sex / gender column** – `gender_code` is assumed in `V_UK_PERSON`,
   coded as `"M"` / `"F"` (also handles `"MALE"` / `"FEMALE"` / `"1"` /
   `"2"`). Verify column name and value coding in `uk-dictionary.xlsx`.

6. **Diagnosis classification** – PSO vs AD is determined by label
   string-matching. If ICD-10 code-range logic is preferred (e.g., L40.x =
   PSO, L20.x = AD), replace `str_detect(tolower(label), ...)` with
   `str_detect(code_group, "^L40")` / `"^L20"` in `00_global.R` Steps 5b
   and 5c.

7. **Vtama product availability** – `05_vtama_switching.R` will stop with an
   informative error if no product IDs are found for ATC D05AX27 in
   `V_UK_PRODUCT`. If Tapinarof is not yet present in the product table, the
   program cannot run.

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
