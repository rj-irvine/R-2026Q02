# ============================================================
# STUDY:   Psoriasis (PSO) and Atopic Dermatitis (AD)
#          Dermatology Descriptive Analysis
# PROGRAM: 01_population.R
# PURPOSE: Derive the study population, assign cohorts, and
#          produce Table 1 (patient funnel / attrition).
#
# COHORT RULES:
#   - Index date   = date of FIRST recorded PSO or AD diagnosis
#                    with event year >= 2016
#   - Cohort 1     = Psoriasis          (first diagnosis is PSO)
#   - Cohort 2     = Atopic Dermatitis  (first diagnosis is AD)
#   - Index age    = year(index_date) - year_of_birth
#
# SNOWFLAKE STRATEGY:
#   codes_dx_lazy (defined in derm_00_global.R) is a lazy tbl
#   derived entirely from existing Snowflake tables. No data is
#   written to Snowflake; the full join runs as a single query.
#
# OUTPUT:
#   output/data/dx_patients.rds  – one row per patient, local
#   output/data/tbl1.rds         – Table 1 funnel data frame
# ============================================================

#source("00_global.R")

# ---- Step 1: Total observable population -----------------------------------
# Single aggregation query; count distinct patients in V_UK_PERSON.

message("[01] Counting total observable patients ...")

n_total <- person |>
  summarise(n = n_distinct(person_id)) |>
  collect() |>
  pull(n)

message(glue(
  "[01] Total patients in database: {format(n_total, big.mark = ',')}"
))


# ---- Step 2: Build diagnosis event query (fully server-side) ---------------
# Join contact → contact_diagnostics → codes_dx_lazy.
# codes_dx_lazy is a lazy Snowflake tbl (see derm_00_global.R Step 5c),
# so this entire chain executes as a single SQL query in Snowflake.
# No data is written; no copy_to is needed.

message("[01] Building diagnosis event query ...")

dx_events <- contact |>
  select(person_id, contact_id, event_date = start_date) |>
  inner_join(
    contact_diagnostics |> select(contact_id, diagnostic_code),
    by = "contact_id"
  ) |>
  inner_join(
    codes_dx_lazy |>
      select(code, condition, cohort) |>
      rename(diagnostic_code = code),
    by = "diagnostic_code"
  ) |>
  filter(year(event_date) >= 2016)


# ---- Step 3: Restrict to patients with ≥2 qualifying diagnoses -------------
# Count diagnosis events per patient in Snowflake, then keep only those with
# at least 2 events. This filter runs server-side before any collect().

message("[01] Filtering to patients with ≥2 qualifying diagnoses ...")

dx_qualifying <- dx_events |>
  group_by(person_id) |>
  mutate(n_dx = n()) |>
  ungroup() |>
  filter(n_dx >= 2L)


# ---- Step 4: Select first diagnosis per patient (server-side window fn) ----
# window_order() sets ORDER BY inside ROW_NUMBER().
# group_by() sets PARTITION BY. Keeps only the earliest event per patient.

message("[01] Selecting first diagnosis per patient ...")

dx_first <- dx_qualifying |>
  window_order(person_id, event_date) |>
  group_by(person_id) |>
  filter(row_number() == 1) |>
  ungroup()


# ---- Step 5: Add patient demographics from V_UK_PERSON (server-side) ------
# NOTE: Verify the sex/gender column name in uk-dictionary.xlsx.
#       Common options: gender_code, sex, patient_gender.
#       Update the select() and case_when() below if the column name differs.

message("[01] Joining patient demographics ...")

dx_first <- dx_first |>
  left_join(
    person |> select(person_id, year_of_birth, gender_code),
    by = "person_id"
  ) |>
  mutate(
    index_year = year(event_date),
    index_age = index_year - year_of_birth,
    index_age_group = case_when(
      index_age < 18 ~ "<18",
      index_age >= 18 & index_age <= 34 ~ "18-34",
      index_age >= 35 & index_age <= 49 ~ "35-49",
      index_age >= 50 & index_age <= 65 ~ "50-65",
      index_age > 65 ~ ">65",
      TRUE ~ NA_character_
    ),
    sex = case_when(
      toupper(gender_code) %in% c("M", "MALE", "1") ~ "Male",
      toupper(gender_code) %in% c("F", "FEMALE", "2") ~ "Female",
      TRUE ~ "Unknown / Not Recorded"
    )
  )


# ---- Step 6: Single collect into local R session ---------------------------
# This is the only collect() in this program. The entire derivation above
# ran as a single composed SQL statement in Snowflake.

message("[01] Collecting study population (this may take a moment) ...")

dx_patients <- dx_first |>
  collect() |>
  mutate(
    index_age_group = factor(
      index_age_group,
      levels = c("<18", "18-34", "35-49", "50-65", ">65"),
      ordered = TRUE
    ),
    sex = factor(sex, levels = c("Male", "Female", "Unknown / Not Recorded")),
    cohort_label = factor(
      condition,
      levels = c("Psoriasis", "Atopic Dermatitis")
    )
  )

message(glue(
  "[01] Study population: {format(nrow(dx_patients), big.mark = ',')} patients"
))


# ---- Step 7: Build Table 1 – Patient Funnel --------------------------------
# Rows:
#   1   Total observable patients in the UK database
#   2   Patients with ≥1 PSO or AD diagnosis (index year ≥ 2016)
#   3   Patients with ≥2 PSO or AD diagnoses (study population)
#   3a  Cohort 1: Psoriasis
#   3b  Cohort 2: Atopic Dermatitis

message("[01] Building Table 1 ...")

# Count ≥1 dx patients (pre-filter) directly from Snowflake
n_dx_any <- dx_events |>
  summarise(n = n_distinct(person_id)) |>
  collect() |>
  pull(n)

n_dx  <- nrow(dx_patients)
n_pso <- sum(dx_patients$cohort == 1L, na.rm = TRUE)
n_ad  <- sum(dx_patients$cohort == 2L, na.rm = TRUE)

tbl1 <- tribble(
  ~row , ~description                                                                             , ~n       ,
  "1"  , "Total observable patients in UK database"                                               , n_total  ,
  "2"  , "Patients with ≥1 recorded Psoriasis or Atopic Dermatitis diagnosis (index year ≥2016)"  , n_dx_any ,
  "3"  , "Patients with ≥2 recorded Psoriasis or Atopic Dermatitis diagnoses (study population)"  , n_dx     ,
  "3a" , "  Cohort 1: Psoriasis (index diagnosis = Psoriasis)"                                    , n_pso    ,
  "3b" , "  Cohort 2: Atopic Dermatitis (index diagnosis = Atopic Dermatitis)"                    , n_ad
) |>
  mutate(
    pct_of_total  = ifelse(row == "1", NA_real_, round(n / n_total * 100, 1)),
    pct_of_dx_pop = case_when(
      row %in% c("1", "2", "3") ~ NA_real_,
      TRUE ~ round(n / n_dx * 100, 1)
    ),
    n_display = format(n, big.mark = ","),
    display = case_when(
      row == "1"  ~ n_display,
      row %in% c("2", "3") ~ glue("{n_display} ({pct_of_total}% of total)"),
      TRUE ~ glue("{n_display} ({pct_of_dx_pop}% of study population)")
    )
  )

print(tbl1 |> select(row, description, n_display, pct_of_total, pct_of_dx_pop))


# ---- Step 7: Save outputs --------------------------------------------------

message("[01] Saving outputs ...")

saveRDS(dx_patients, "output/data/dx_patients.rds")
saveRDS(tbl1, "output/data/tbl1.rds")

message(
  "[01] Complete. Saved: output/data/dx_patients.rds, output/data/tbl1.rds"
)
