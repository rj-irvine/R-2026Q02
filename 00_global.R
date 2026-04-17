# Load packages required for study ----
suppressPackageStartupMessages({
  library(tidyverse)
  library(readxl)
  library(dbplyr)
  library(janitor)
  library(glue)
  library(openxlsx)
  library(DBI)
  library(MatchIt)
  library(gt)
  library(openxlsx)
  library(labelled)
  library(writexl)
  library(gridExtra)
})

# Establish Snowflake Connection ----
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
  print("Snowflake connection has been established.")
} else {
  print("Snowflake connect already established.")
}

codelist <- tbl(con, I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_CODELIST")) |>
  rename_all(tolower) |>
  select(
    -job_id,
    -created_date,
    -updated_date,
    -status_code
  )
product <- tbl(con, I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_PRODUCT")) |>
  rename_all(tolower) |>
  select(
    -job_id,
    -created_date,
    -updated_date,
    -status_code
  )
codelist_translate <- tbl(
  con,
  I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_CODELIST")
) |>
  rename_all(tolower) |>
  select(
    -job_id,
    -created_date,
    -updated_date,
    -status_code
  )
person <- tbl(con, I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_PERSON")) |>
  rename_all(tolower) |>
  select(
    -job_id,
    -created_date,
    -updated_date,
    -status_code
  )
contact_diagnostics <- tbl(
  con,
  I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_CONTACT_DIAGNOSTICS")
) |>
  rename_all(tolower) |>
  select(
    -job_id,
    -created_date,
    -updated_date,
    -status_code
  )
referral <- tbl(
  con,
  I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_UK_REFERRAL")
) |>
  rename_all(tolower) |>
  select(
    -job_id,
    -created_date,
    -updated_date,
    -status_code
  )
contact <- tbl(
  con,
  I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_CONTACT")
) |>
  rename_all(tolower) |>
  select(
    -job_id,
    -created_date,
    -updated_date,
    -status_code
  )
contact_prescriptions <- tbl(
  con,
  I("ORD_IDMT.ORD_CEGEDIM_PUB.V_UK_CONTACT_PRESCRIPTIONS")
) |>
  rename_all(tolower) |>
  select(
    -job_id,
    -created_date,
    -updated_date,
    -status_code
  )

# Create study codelist(s) ----
## Product codes ----
codes_rx <- read_excel("codelist.xlsx", sheet = "rx") |>
  inner_join(
    product |> collect(),
    join_by(atc_code == product_atc_code)
  ) 
  
## Diagnosis Codes ----
codes_dx_label <- read_excel("codelist.xlsx", sheet = "dx")
codes_dx <- codelist |>
  filter(
    list_code == "diagnostic_code" &
      (str_detect(tolower(label), "dermatitis") |
        str_detect(tolower(label), "psoriasis")) &
      !str_detect(tolower(label), "fh") &
      !str_detect(tolower(label), "family") &
      str_detect(code_group, "L")
  )

# INUK.38Gg.00 = "Psoriasis area and severity index", investigate to see how population among patpop
