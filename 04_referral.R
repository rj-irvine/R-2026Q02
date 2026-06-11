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
  filter(diagnostic_code %in% !!codes_referral$code) |>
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


# ---- Step 4: Helper functions ----------------------------------------------

# build_referral_table: summary stats grouped by cohort × first medication.
# dx_data and ref_data must share person_id; ref_data must have days_to_referral.
build_referral_table <- function(ref_data, dx_data) {
  cohort_totals <- dx_data |>
    count(cohort_label, name = "cohort_total")

  # Join first medication onto ref_data (NA = no treatment recorded)
  ref_with_rx <- ref_data |>
    left_join(
      rx_first |> select(person_id, medication),
      by = "person_id"
    ) |>
    mutate(medication = replace_na(medication, "No treatment recorded"))

  ref_with_rx |>
    group_by(cohort_label, medication) |>
    summarise(
      n_referral  = n(),
      mean_days   = round(mean(days_to_referral,              na.rm = TRUE), 1),
      sd_days     = round(sd(days_to_referral,                na.rm = TRUE), 1),
      median_days = round(median(days_to_referral,            na.rm = TRUE), 1),
      q1_days     = round(quantile(days_to_referral, 0.25,   na.rm = TRUE), 1),
      q3_days     = round(quantile(days_to_referral, 0.75,   na.rm = TRUE), 1),
      min_days    = min(days_to_referral,                     na.rm = TRUE),
      max_days    = max(days_to_referral,                     na.rm = TRUE),
      .groups = "drop"
    ) |>
    left_join(cohort_totals, by = "cohort_label") |>
    mutate(
      `Cohort`             = cohort_label,
      `First Treatment`    = medication,
      `N with referral`    = format(n_referral, big.mark = ","),
      `Referral rate`      = glue("{round(n_referral / cohort_total * 100, 1)}%"),
      `Mean (SD), days`    = glue("{mean_days} ({sd_days})"),
      `Median [IQR], days` = glue("{median_days} [{q1_days}–{q3_days}]"),
      `Min, days`          = as.character(min_days),
      `Max, days`          = as.character(max_days)
    ) |>
    select(
      `Cohort`,
      `First Treatment`,
      `N with referral`,
      `Referral rate`,
      `Mean (SD), days`,
      `Median [IQR], days`,
      `Min, days`,
      `Max, days`
    ) |>
    arrange(`Cohort`, `First Treatment` == "No treatment recorded", `First Treatment`)
}

# build_referral_figure: box + jitter of days_to_referral by cohort, faceted by
# first treatment. "No treatment recorded" patients excluded from the visual.
build_referral_figure <- function(ref_data, title, subtitle) {
  plot_data <- ref_data |>
    left_join(
      rx_first |> select(person_id, medication),
      by = "person_id"
    ) |>
    filter(!is.na(medication)) # keep only treated patients for the visual

  ggplot(
    plot_data,
    aes(x = cohort_label, y = days_to_referral, fill = cohort_label)
  ) +
    geom_boxplot(
      outlier.shape = NA,
      alpha = 0.6,
      width = 0.5
    ) +
    geom_jitter(
      aes(color = cohort_label),
      width = 0.15,
      alpha = 0.25,
      size = 0.8
    ) +
    facet_wrap(~ medication, scales = "free_y") +
    scale_fill_manual(values  = cohort_colors) +
    scale_color_manual(values = cohort_colors) +
    scale_y_continuous(labels = label_comma()) +
    labs(
      title    = title,
      subtitle = subtitle,
      x        = NULL,
      y        = "Days from Index Diagnosis to First Referral",
      fill     = NULL,
      color    = NULL
    ) +
    theme_minimal(base_size = 11) +
    theme(
      legend.position      = "bottom",
      plot.title           = element_text(face = "bold"),
      panel.grid.minor     = element_blank(),
      strip.text           = element_text(face = "bold"),
      axis.text.x          = element_blank(),
      axis.ticks.x         = element_blank()
    )
}


# ---- Step 5: Build Table 4a (all patients) and 4b (pediatric, age <18) -----

message("[04] Building Table 4a (all patients) ...")

tbl4a <- build_referral_table(ref_first, dx_patients)
print(tbl4a)

message("[04] Building Table 4b (pediatric: index age <18) ...")

dx_ped    <- dx_patients |> filter(index_age < 18)
ref_first_ped <- ref_first |> filter(person_id %in% dx_ped$person_id)

tbl4b <- build_referral_table(ref_first_ped, dx_ped)
print(tbl4b)


# ---- Step 6: Figures 4a and 4b ---------------------------------------------

message("[04] Building Figure 4a (all patients) ...")

fig4a <- build_referral_figure(
  ref_first,
  title    = "Time to First Referral by Cohort and First Treatment",
  subtitle = "All patients; days from index diagnosis; treated patients only"
)

ggsave(
  "output/figures/fig4a_referral.png",
  fig4a,
  width = 11, height = 7, dpi = 300, bg = "white"
)
message("[04] Saved: output/figures/fig4a_referral.png")

message("[04] Building Figure 4b (pediatric: index age <18) ...")

fig4b <- build_referral_figure(
  ref_first_ped,
  title    = "Time to First Referral by Cohort and First Treatment – Pediatric (Index Age <18)",
  subtitle = "Pediatric patients only; days from index diagnosis; treated patients only"
)

ggsave(
  "output/figures/fig4b_referral_ped.png",
  fig4b,
  width = 11, height = 7, dpi = 300, bg = "white"
)
message("[04] Saved: output/figures/fig4b_referral_ped.png")


# ---- Step 7: Save Tables 4a and 4b ----------------------------------------

saveRDS(tbl4a, "output/data/tbl4a.rds")
saveRDS(tbl4b, "output/data/tbl4b.rds")
message("[04] Complete. Saved: output/data/tbl4a.rds, output/data/tbl4b.rds")
