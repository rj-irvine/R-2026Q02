# ============================================================
# STUDY:   Psoriasis (PSO) and Atopic Dermatitis (AD)
#          Dermatology Descriptive Analysis
# PROGRAM: 03_treatment.R
# PURPOSE: Identify each patient's FIRST dermatological
#          treatment on or after their index diagnosis date.
#          Produce Table 3 and an associated bar chart.
#
# TREATMENT SCOPE: Products defined in codes_rx (codelist.xlsx
#   "rx" sheet filtered via ATC code to dermatology agents).
#
# SNOWFLAKE STRATEGY:
#   get_dx_patients_remote() (defined in derm_00_global.R)
#   re-derives the study population as a lazy Snowflake tbl.
#   This is joined directly to the prescription table so the
#   entire filter + join runs server-side. No data is written
#   to Snowflake; collect() is called once on the final result.
#
# NOTE:    Verify V_UK_PRESCRIPTION table name and its column
#          names (product_id, start_date) in uk-dictionary.xlsx.
#
# INPUT:   output/data/dx_patients.rds  (from derm_01_population.R)
#          — used only for local labelling and "no treatment"
#            denominator; not pushed back to Snowflake.
# OUTPUT:
#   output/data/tbl3.rds
#   output/figures/fig3_first_treatment.png
# ============================================================

#source("00_global.R")

dx_patients <- readRDS("output/data/dx_patients.rds")


# ---- Step 1: Prepare local reference objects -------------------------------
# study_product_ids: small integer/character vector injected into Snowflake
# filter via %in% — safe for a codelist of ~10–100 products.

message("[03] Preparing local reference objects ...")

study_product_ids <- codes_rx |> pull(product_id) |> unique()


# ---- Step 2: Build prescription event query (fully server-side) -----------
# get_dx_patients_remote() returns a lazy tbl of first-diagnosis records.
# Joining it directly to the prescription table composes a single SQL
# statement that runs entirely in Snowflake — no copy_to needed.

message("[03] Building prescription event query ...")

study_pop_remote <- get_dx_patients_remote()

rx_events <- prescription |>
  select(person_id, rx_date = start_date, product_id) |>
  inner_join(study_pop_remote, by = "person_id") |> # restrict to study patients
  filter(
    product_id %in% !!study_product_ids, # restrict to study drugs
    rx_date >= index_date # on or after index diagnosis
  )


# ---- Step 3: Select first prescription per patient (server-side) ----------

message("[03] Selecting first prescription per patient ...")

rx_first_remote <- rx_events |>
  window_order(person_id, rx_date) |>
  group_by(person_id) |>
  filter(row_number() == 1) |>
  ungroup()


# ---- Step 4: Single collect and merge with local labels -------------------

message("[03] Collecting first prescription data ...")

rx_first <- rx_first_remote |>
  collect() |>
  left_join(codes_rx |> select(product_id, medication), by = "product_id") |>
  left_join(
    dx_patients |> select(person_id, cohort_label, cohort),
    by = "person_id"
  )

message(glue(
  "[03] Patients with a qualifying first treatment: {format(nrow(rx_first), big.mark = ',')}"
))


# ---- Step 5: Flag patients with no treatment recorded ----------------------
# Full denominator comes from dx_patients (local); left join adds medication
# for patients who had a prescription, NA for those who did not.

message("[03] Flagging patients with no treatment recorded ...")

rx_all_patients <- dx_patients |>
  select(person_id, cohort_label, cohort) |>
  left_join(rx_first |> select(person_id, medication), by = "person_id") |>
  mutate(medication = replace_na(medication, "No treatment recorded"))


# ---- Step 6: Build Table 3a (all patients) and 3b (pediatric, age <18) -----
# One row per medication, stratified by cohort.
# Column % denominator = total patients in that cohort (inc. no treatment).

message("[03] Building Table 3a (all patients) ...")

build_treatment_table <- function(rx_data, dx_data) {
  cohort_totals <- dx_data |>
    count(cohort_label, name = "cohort_total")

  rx_data |>
    group_by(cohort_label, medication) |>
    summarise(n = n(), .groups = "drop") |>
    left_join(cohort_totals, by = "cohort_label") |>
    mutate(
      pct = round(n / cohort_total * 100, 1),
      display = glue("{format(n, big.mark = ',')} ({pct}%)")
    ) |>
    select(cohort_label, medication, display) |>
    pivot_wider(
      names_from = cohort_label,
      values_from = display,
      values_fill = "0 (0.0%)"
    ) |>
    rename(Treatment = medication) |>
    arrange(Treatment == "No treatment recorded", Treatment)
}

cohort_totals <- dx_patients |>
  count(cohort_label, name = "cohort_total")

tbl3a <- build_treatment_table(rx_all_patients, dx_patients)
print(tbl3a)

message("[03] Building Table 3b (pediatric: index age <18) ...")

dx_ped    <- dx_patients |> filter(index_age < 18)
rx_ped    <- dx_ped |>
  select(person_id, cohort_label, cohort) |>
  left_join(rx_first |> select(person_id, medication), by = "person_id") |>
  mutate(medication = replace_na(medication, "No treatment recorded"))

tbl3b <- build_treatment_table(rx_ped, dx_ped)
print(tbl3b)


# ---- Step 7: Figure 3a/3b – First treatment frequency by cohort -----------
# Horizontal bar chart; "No treatment recorded" excluded from visual.

build_treatment_figure <- function(rx_data, dx_data, title, subtitle) {
  cohort_totals <- dx_data |> count(cohort_label, name = "cohort_total")

  plot_data <- rx_data |>
    filter(medication != "No treatment recorded") |>
    group_by(cohort_label, medication) |>
    summarise(n = n(), .groups = "drop") |>
    left_join(cohort_totals, by = "cohort_label") |>
    mutate(pct = round(n / cohort_total * 100, 1))

  med_order <- plot_data |>
    group_by(medication) |>
    summarise(total = sum(n), .groups = "drop") |>
    arrange(total) |>
    pull(medication)

  plot_data <- plot_data |>
    mutate(medication = factor(medication, levels = med_order))

  ggplot(plot_data, aes(x = n, y = medication, fill = cohort_label)) +
    geom_col(
      position = position_dodge(width = 0.8),
      color = "black",
      linewidth = 0.25,
      width = 0.75
    ) +
    geom_text(
      aes(label = glue("{pct}%")),
      position = position_dodge(width = 0.8),
      hjust = -0.15,
      size = 3
    ) +
    scale_fill_manual(values = cohort_colors) +
    scale_x_continuous(
      labels = label_comma(),
      expand = expansion(mult = c(0, 0.18))
    ) +
    labs(
      title = title,
      subtitle = subtitle,
      x = "Number of Patients",
      y = NULL,
      fill = NULL
    ) +
    theme_minimal(base_size = 12) +
    theme(
      legend.position = "bottom",
      plot.title = element_text(face = "bold"),
      panel.grid.minor = element_blank(),
      panel.grid.major.y = element_blank()
    )
}

message("[03] Building Figure 3a (all patients) ...")

fig3a <- build_treatment_figure(
  rx_all_patients,
  dx_patients,
  title    = "First Dermatological Treatment by Cohort",
  subtitle = "All patients; on or after index diagnosis; excludes patients with no treatment recorded"
)

ggsave(
  "output/figures/fig3a_first_treatment.png",
  fig3a,
  width = 9, height = 6, dpi = 300, bg = "white"
)
message("[03] Saved: output/figures/fig3a_first_treatment.png")

message("[03] Building Figure 3b (pediatric: index age <18) ...")

fig3b <- build_treatment_figure(
  rx_ped,
  dx_ped,
  title    = "First Dermatological Treatment by Cohort – Pediatric (Index Age <18)",
  subtitle = "Pediatric patients only; on or after index diagnosis; excludes patients with no treatment recorded"
)

ggsave(
  "output/figures/fig3b_first_treatment_ped.png",
  fig3b,
  width = 9, height = 6, dpi = 300, bg = "white"
)
message("[03] Saved: output/figures/fig3b_first_treatment_ped.png")


# ---- Step 8: Save Tables 3a and 3b ----------------------------------------

saveRDS(tbl3a, "output/data/tbl3a.rds")
saveRDS(tbl3b, "output/data/tbl3b.rds")
message("[03] Complete. Saved: output/data/tbl3a.rds, output/data/tbl3b.rds")
