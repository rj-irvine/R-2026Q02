# ============================================================
# STUDY:   Psoriasis (PSO) and Atopic Dermatitis (AD)
#          Dermatology Descriptive Analysis
# PROGRAM: 04_referral.R
# PURPOSE: Calculate time to first referral (days from index
#          diagnosis) stratified by cohort. Produce Table 4.
#
# REFERRAL SCOPE: All referrals in V_UK_UK_REFERRAL on or
#   after the patient's index diagnosis date.
#   To restrict to dermatology referrals only, uncomment the
#   specialty filter in Step 2 and adjust the code value to
#   match the specialty coding in uk-dictionary.xlsx.
#
# SNOWFLAKE STRATEGY:
#   get_dx_patients_remote() (defined in derm_00_global.R)
#   re-derives the study population as a lazy Snowflake tbl.
#   This is joined directly to the referral table so the
#   entire filter + join runs server-side. No data is written
#   to Snowflake; collect() is called once on the final result.
#
# NOTE:    Verify column names for referral date and specialty
#          in uk-dictionary.xlsx. Commonly: start_date or
#          referral_date; referral_specialty_code.
#
# INPUT:   output/data/dx_patients.rds  (from derm_01_population.R)
#          — used only for cohort labelling after collect().
# OUTPUT:
#   output/data/tbl4.rds
# ============================================================

#source("00_global.R")

dx_patients <- readRDS("output/data/dx_patients.rds")


# ---- Step 1: Build referral event query (fully server-side) ----------------
# get_dx_patients_remote() returns a lazy tbl of first-diagnosis records.
# Joining it to the referral table composes a single SQL statement that
# runs entirely in Snowflake — no copy_to needed.

message("[04] Building referral event query ...")

study_pop_remote <- get_dx_patients_remote()

ref_events <- referral |>
  filter(diagnostic_code %in% c("INUK.3871100", "INUK.8H43.00", "INUK.8HJD.00", "INUK.8HTu.00", "INUK.8HVI.00", "INUK.8Hkq.00", "INUK.8HlJ400",
 "INUK.8T0D.00", "INUK.9N1S.00", "INUK.9NI0.00", "INUK.ZL5AB00", "INUK.ZQ35.00", "INUK.ZQ36.00")) |>
  select(
    person_id,
    ref_date = event_date # NOTE: verify column name in uk-dictionary.xlsx
  ) |>
  inner_join(study_pop_remote, by = "person_id") |> # restrict to study patients
  filter(ref_date >= index_date) # on or after index diagnosis


# ---- Step 2: Select first referral per patient (server-side) --------------

message("[04] Selecting first referral per patient ...")

ref_first_remote <- ref_events |>
  window_order(person_id, ref_date) |>
  group_by(person_id) |>
  filter(row_number() == 1) |>
  ungroup()


# ---- Step 3: Single collect and merge with local cohort labels ------------

message("[04] Collecting first referral data ...")

ref_first <- ref_first_remote |>
  collect() |>
  mutate(
    days_to_referral = as.numeric(difftime(
      ref_date,
      index_date,
      units = "days"
    ))
  ) |>
  left_join(
    dx_patients |> select(person_id, cohort_label, cohort),
    by = "person_id"
  )

message(glue(
  "[04] Patients with a referral on/after index date: {format(nrow(ref_first), big.mark = ',')} ",
  "({round(nrow(ref_first) / nrow(dx_patients) * 100, 1)}% of study population)"
))


# ---- Step 4: Build Table 4 ------------------------------------------------
# Summary statistics for time to first referral in days, stratified by cohort.
# Patients without any referral are excluded from the continuous statistics
# but are reflected in the referral rate denominator.

message("[04] Building Table 4 ...")

cohort_totals <- dx_patients |>
  count(cohort_label, name = "cohort_total")

# Continuous stats for patients who had a referral
ref_stats <- ref_first |>
  group_by(cohort_label) |>
  summarise(
    n_referral = n(),
    mean_days = round(mean(days_to_referral, na.rm = TRUE), 1),
    sd_days = round(sd(days_to_referral, na.rm = TRUE), 1),
    median_days = round(median(days_to_referral, na.rm = TRUE), 1),
    q1_days = round(quantile(days_to_referral, 0.25, na.rm = TRUE), 1),
    q3_days = round(quantile(days_to_referral, 0.75, na.rm = TRUE), 1),
    min_days = min(days_to_referral, na.rm = TRUE),
    max_days = max(days_to_referral, na.rm = TRUE),
    .groups = "drop"
  ) |>
  left_join(cohort_totals, by = "cohort_label") |>
  mutate(
    `N with referral` = format(n_referral, big.mark = ","),
    `Referral rate` = glue("{round(n_referral / cohort_total * 100, 1)}%"),
    `Mean (SD), days` = glue("{mean_days} ({sd_days})"),
    `Median [IQR], days` = glue("{median_days} [{q1_days}–{q3_days}]"),
    `Min, days` = as.character(min_days),
    `Max, days` = as.character(max_days)
  ) |>
  select(
    cohort_label,
    `N with referral`,
    `Referral rate`,
    `Mean (SD), days`,
    `Median [IQR], days`,
    `Min, days`,
    `Max, days`
  )

# Pivot to wide format: one column per cohort, one row per statistic
tbl4 <- ref_stats |>
  pivot_longer(
    cols = -cohort_label,
    names_to = "Statistic",
    values_to = "value"
  ) |>
  pivot_wider(names_from = cohort_label, values_from = value)

print(tbl4)


# ---- Step 5: Save Table 4 -------------------------------------------------

saveRDS(tbl4, "output/data/tbl4.rds")
message("[04] Complete. Saved: output/data/tbl4.rds")
