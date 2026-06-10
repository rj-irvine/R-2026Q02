# ============================================================
# STUDY:   Psoriasis (PSO) and Atopic Dermatitis (AD)
#          Dermatology Descriptive Analysis
# PROGRAM: 00_global.R
# PURPOSE: Load packages, open Snowflake connection, create
#          lazy table references, load study codelists, and
#          define shared constants (palette, output dirs).
#          All other programs source this file first.
# NOTE:    No data is written to Snowflake. collect() is
#          deferred to individual analysis programs.
# ============================================================

# ---- Step 1: Load required packages ----------------------------------------

suppressPackageStartupMessages({
  library(tidyverse) # dplyr, ggplot2, tidyr, purrr, etc.
  library(readxl) # read codelist.xlsx
  library(dbplyr) # SQL back-end for dplyr
  library(janitor) # clean_names()
  library(glue) # string interpolation
  library(openxlsx) # write formatted Excel workbooks
  library(DBI) # database interface
  library(gt) # publication-ready table rendering
  library(writexl) # lightweight xlsx writer (fallback)
  library(gridExtra) # tableGrob for embedding tables in ggplots
  library(scales) # percent(), comma() formatters
  library(ggalluvial) # alluvial / Sankey diagrams (Fig 6)
})


# ---- Step 2: Define study-wide colour palette ------------------------------

color_palette <- c(
  primary = "#e20177", # Organon pink  – Atopic Dermatitis
  secondary = "#1b4198", # Organon navy  – Psoriasis
  success = "#54b948", # Organon green – positive highlights
  accent = "#00A3A3", # Organon teal  – neutral/reference
  black = "#000000"
)

# Cohort colour mapping used in every stratified visual
cohort_colors <- c(
  "Psoriasis" = unname(color_palette["secondary"]), # navy
  "Atopic Dermatitis" = unname(color_palette["primary"]) # pink
)


# ---- Step 3: Establish Snowflake connection --------------------------------

if (!exists("con")) {
  readRenviron(
    "/organon/projects/or_analytics/irvinery/snowflake_passkey.Renviron"
  )
  con <- dbConnect(
    odbc::odbc(),
    Driver = "snowflake",
    UID = Sys.getenv("SNOWFLAKE_USER"),
    PWD = Sys.getenv("SNOWFLAKE_TOKEN"),
    Database = "ORD_IDTM",
    Server = Sys.getenv("SNOWFLAKE_SERVER"),
    Warehouse = "ORD_IDMT_WH"
  )
  message("[derm_00] Snowflake connection established.")
} else {
  message("[derm_00] Reusing existing Snowflake connection.")
}


# ---- Step 4: Define lazy base-table references (no collect) ----------------

.drop_admin <- function(tbl_ref) {
  tbl_ref |>
    rename_all(tolower) |>
    select(-any_of(c("job_id", "created_date", "updated_date", "status_code")))
}

codelist <- tbl(con, I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_CODELIST")) |>
  .drop_admin()
product <- tbl(con, I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_PRODUCT")) |> .drop_admin()
person <- tbl(con, I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_PERSON")) |> .drop_admin()
contact <- tbl(con, I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_CONTACT")) |> .drop_admin()

contact_diagnostics <- tbl(
  con,
  I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_CONTACT_DIAGNOSTICS")
) |>
  .drop_admin()

referral <- tbl(
  con,
  I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_UK_REFERRAL")
) |>
  .drop_admin()

# NOTE: Verify this prescription table name against uk-dictionary.xlsx.
prescription <- tbl(
  con,
  I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_CONTACT_PRESCRIPTIONS")
) |>
  .drop_admin() |>
  right_join(
    contact |> select(person_id, contact_id, start_date),
    by = "contact_id"
  )


# ---- Step 5: Study codelists -----------------------------------------------

## 5a. Treatment (Rx) codes ----
#  Collected once here because it is small and used only for local joins/labels.
codes_rx <- read_excel("codelist.xlsx", sheet = "rx") |>
  clean_names() |>
  inner_join(
    product |> collect(),
    join_by(atc_code == product_atc_code)
  )

## 5b. Diagnosis code reference – LOCAL copy (for display / labelling) -------
#  Collected here because the codelist table is small (~thousands of rows).
codes_dx <- codelist |>
  filter(
    list_code == "diagnostic_code",
    str_detect(code_group, "^L"),
    str_detect(tolower(label), "psoriasis|dermatitis"),
    !str_detect(tolower(label), "family"),
    !str_detect(tolower(label), " fh")
  ) |>
  collect() |>
  mutate(
    condition = case_when(
      str_detect(tolower(label), "psoriasis") ~ "Psoriasis",
      str_detect(tolower(label), "atopic|dermatitis") ~ "Atopic Dermatitis",
      TRUE ~ NA_character_
    ),
    cohort = case_when(
      str_detect(tolower(label), "psoriasis") ~ 1L,
      str_detect(tolower(label), "atopic|dermatitis") ~ 2L,
      TRUE ~ NA_integer_
    )
  ) |>
  filter(!is.na(condition))

## 5c. Diagnosis code reference – LAZY Snowflake tbl (for server-side joins) -
#  Identical logic to 5b but never collected, so it can be composed into
#  larger Snowflake queries without writing anything to the database.
#  Used by get_dx_patients_remote() below and by derm_01_population.R.
codes_dx_lazy <- codelist |>
  filter(
    list_code == "diagnostic_code",
    str_detect(code_group, "^L"),
    str_detect(tolower(label), "psoriasis|dermatitis"),
    !str_detect(tolower(label), "family"),
    !str_detect(tolower(label), " fh")
  ) |>
  mutate(
    condition = case_when(
      str_detect(tolower(label), "psoriasis") ~ "Psoriasis",
      str_detect(tolower(label), "atopic|dermatitis") ~ "Atopic Dermatitis",
      TRUE ~ NA_character_
    ),
    cohort = case_when(
      str_detect(tolower(label), "psoriasis") ~ 1L,
      str_detect(tolower(label), "atopic|dermatitis") ~ 2L,
      TRUE ~ NA_integer_
    )
  ) |>
  filter(!is.na(condition))

## 5d. Referral code reference ------------------------------------------------
#  Source: possible_referral_codes.xlsx (manually reviewed dermatology codes).
#  codes_referral: local tibble for labelling and code injection.
#  referral_codes_lazy: lazy Snowflake tbl for server-side joins in 04_referral.R.
codes_referral <- read_excel("possible_referral_codes.xlsx") |>
  clean_names()

referral_codes_lazy <- codelist |>
  filter(
    list_code == "diagnostic_code",
    code %in% !!codes_referral$code
  ) |>
  select(list_code, code, label)


# ---- Step 6: Helper – lazy study population query --------------------------
# Returns a lazy Snowflake tbl: one row per patient, first diagnosis only.
# Programs 03 and 04 call this to join prescriptions / referrals server-side
# without needing to upload or write anything to Snowflake.
# Programs that need local data (02) use dx_patients.rds written by 01.

get_dx_patients_remote <- function() {
  contact |>
    select(person_id, contact_id, index_date = start_date) |>
    inner_join(
      contact_diagnostics |> select(contact_id, diagnostic_code),
      by = "contact_id"
    ) |>
    inner_join(
      # codes_dx_lazy lives in Snowflake – no upload needed
      codes_dx_lazy |>
        select(code, condition, cohort) |>
        rename(diagnostic_code = code),
      by = "diagnostic_code"
    ) |>
    filter(year(index_date) >= 2016) |>
    window_order(person_id, index_date) |>
    group_by(person_id) |>
    filter(row_number() == 1) |>
    ungroup() |>
    select(person_id, index_date, condition, cohort)
}


# ---- Step 7: Create output directories ------------------------------------

for (d in c("output", "output/figures", "output/data")) {
  if (!dir.exists(d)) dir.create(d, recursive = TRUE)
}

message("[derm_00] Global setup complete.")
