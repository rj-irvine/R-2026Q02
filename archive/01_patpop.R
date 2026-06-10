source("00_global.R")

# Get Psoriasis and Atopic Dermatitis patients' first diagnosis ----
dx_patients <- contact |>
  select(person_id, contact_id, event_date = start_date) |>
  right_join(
    contact_diagnostics |> select(contact_id, diagnostic_code),
    by = "contact_id"
  ) |>
  inner_join(
    codes_dx |> select(code, label, code_group),
    by = join_by(diagnostic_code == code)
  ) |>
  filter(year(event_date) >= 2016) |>
  window_order(person_id, event_date) |>
  group_by(person_id) |>
  filter(row_number() == 1) |>
  ungroup() |>
  left_join(person |> select(person_id, year_of_birth), by = "person_id") |>
  mutate(
    index_age = year(event_date) - year_of_birth,
    index_age_group = case_when(
      index_age <= 17 ~ "<18",
      index_age <= 34 ~ "18-34",
      index_age <= 49 ~ "35-49",
      index_age <= 65 ~ "50-65",
      index_age > 65 ~ ">65",
      TRUE ~ NA_character_
    )
  ) |>
  collect() |>
  mutate(
    index_age_group = factor(
      index_age_group,
      levels = c("<18", "18-34", "35-49", "50-65", ">65"),
      ordered = TRUE
    )
  ) |>
  left_join(codes_dx_label, by = join_by(x$code_group == y$icd10_code))

# Get all relevant prescriptions for patient population ----
rx_patients <- contact |>
  select(person_id, contact_id, event_date = start_date) |>
  inner_join(
    contact_prescriptions |> select(contact_id, product_id),
    by = "contact_id"
  ) |>
  filter(
    person_id %in% local(dx_patients$person_id),
    product_id %in% local(codes_rx$product_id)
  ) |>
  collect() |>
  inner_join(
    codes_rx |> select(product_id, medication, class, indication),
    by = "product_id"
  ) |>
  inner_join(
    dx_patients |> select(person_id, index_date = event_date, type),
    by = "person_id"
  ) |>
  filter(event_date >= index_date)
