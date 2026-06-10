source("01_patpop.R")

# Table 1. Attrition ----
n_total <- person |> summarise(n = n()) |> collect() |> pull(n)
n_dx    <- nrow(dx_patients)
n_ad    <- dx_patients |> filter(type == 1) |> nrow()
n_pso   <- dx_patients |> filter(type == 2) |> nrow()

table1 <- tibble(
  step = c(
    "Total observable patients in the UK",
    "Patients with a recorded diagnosis of Atopic Dermatitis or Psoriasis",
    "  Atopic Dermatitis",
    "  Psoriasis"
  ),
  n = c(n_total, n_dx, n_ad, n_pso)
)

# Table 2. First treatment on or after date of diagnosis ----
first_rx <- rx_patients |>
  group_by(person_id, type) |>
  slice_min(event_date, n = 1, with_ties = FALSE) |>
  ungroup()

table2 <- first_rx |>
  count(type, medication) |>
  group_by(type) |>
  mutate(pct = scales::percent(n / sum(n), accuracy = 0.1)) |>
  ungroup() |>
  mutate(
    type = case_when(
      type == 1 ~ "Atopic Dermatitis",
      type == 2 ~ "Psoriasis"
    )
  ) |>
  arrange(type, desc(n)) |>
  rename(`Diagnosis` = type, `Medication` = medication, `N` = n, `%` = pct)

# Table 3. Time to First Referral ----
time_to_referral <- referral |>
  select(person_id, referral_date = event_date) |>
  filter(person_id %in% local(dx_patients$person_id)) |>
  collect() |>
  inner_join(
    dx_patients |> select(person_id, index_date = event_date, type),
    by = "person_id"
  ) |>
  filter(referral_date >= index_date) |>
  group_by(person_id, type) |>
  slice_min(referral_date, n = 1, with_ties = FALSE) |>
  ungroup() |>
  mutate(days_to_referral = as.numeric(referral_date - index_date))

table3 <- time_to_referral |>
  group_by(type) |>
  summarise(
    n      = n(),
    mean   = mean(days_to_referral, na.rm = TRUE),
    sd     = sd(days_to_referral, na.rm = TRUE),
    median = median(days_to_referral, na.rm = TRUE),
    p25    = quantile(days_to_referral, 0.25, na.rm = TRUE),
    p75    = quantile(days_to_referral, 0.75, na.rm = TRUE),
    min    = min(days_to_referral, na.rm = TRUE),
    max    = max(days_to_referral, na.rm = TRUE)
  ) |>
  mutate(
    across(c(mean, sd, median, p25, p75, min, max), ~ round(.x, 1)),
    type = case_when(
      type == 1 ~ "Atopic Dermatitis",
      type == 2 ~ "Psoriasis"
    )
  ) |>
  rename(`Diagnosis` = type)

# Output to Excel ----
write_xlsx(
  list(
    "Table 1 - Attrition"         = table1,
    "Table 2 - First Treatment"   = table2,
    "Table 3 - Time to Referral"  = table3
  ),
  "raw_results.xlsx"
)
