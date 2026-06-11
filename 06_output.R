# ============================================================
# STUDY:   Psoriasis (PSO) and Atopic Dermatitis (AD)
#          Dermatology Descriptive Analysis
# PROGRAM: 06_output.R
# PURPOSE: Assemble all tables and figures into a single
#          publication-ready Excel workbook (results.xlsx).
#          One sheet per table; figures embedded on their
#          corresponding sheet. Colour palette is applied
#          consistently to headers and highlights.
#
# SHEET MAP:
#   "Table 1 - Funnel"         Table 1 only (no figure)
#   "Table 2 - Demographics"   Table 2 + Figure 2a + Figure 2b
#   "Table 3a - Treatment"     Table 3a (all) + Figure 3a
#   "Table 3b - Treatment Ped" Table 3b (pediatric) + Figure 3b
#   "Table 4a - Referral"      Table 4a (all) + Figure 4a
#   "Table 4b - Referral Ped"  Table 4b (pediatric) + Figure 4b
#   "Appendix - Codelist"      All diagnostic + treatment codes with labels
#
# INPUT:
#   output/data/tbl1.rds, tbl2.rds, tbl3a.rds, tbl3b.rds, tbl4a.rds, tbl4b.rds
#   output/figures/fig2a_age_density.png
#   output/figures/fig2b_age_group_bar.png
#   output/figures/fig3a_first_treatment.png
#   output/figures/fig3b_first_treatment_ped.png
#   output/figures/fig4a_referral.png
#   output/figures/fig4b_referral_ped.png
# OUTPUT:
#   output/results.xlsx
# ============================================================

#source("00_global.R")

# ---- Step 1: Load all table objects ----------------------------------------

message("[06] Loading table objects ...")

tbl1  <- readRDS("output/data/tbl1.rds")
tbl2  <- readRDS("output/data/tbl2.rds")
tbl3a <- readRDS("output/data/tbl3a.rds")
tbl3b <- readRDS("output/data/tbl3b.rds")
tbl4a <- readRDS("output/data/tbl4a.rds")
tbl4b <- readRDS("output/data/tbl4b.rds")
#tbl5 <- readRDS("output/data/tbl5.rds")

# ---- Step 2: Define shared styles ------------------------------------------
# Derived from color_palette defined in derm_00_global.R.

message("[06] Defining workbook styles ...")

# Header row: white text on primary (pink) background
sty_header_primary <- createStyle(
  fgFill = color_palette["primary"],
  fontColour = "#FFFFFF",
  textDecoration = "bold",
  halign = "center",
  valign = "center",
  border = "Bottom",
  borderColour = color_palette["black"],
  wrapText = TRUE
)

# Sub-header / category rows: white text on secondary (navy) background
sty_header_secondary <- createStyle(
  fgFill = color_palette["secondary"],
  fontColour = "#FFFFFF",
  textDecoration = "bold",
  halign = "left",
  valign = "center"
)

# Body rows – alternating white and light grey
sty_body <- createStyle(
  halign = "left",
  valign = "center",
  border = "TopBottom",
  borderColour = "#D3D3D3"
)

sty_body_alt <- createStyle(
  fgFill = "#F5F5F5",
  halign = "left",
  valign = "center"
)

# Numeric / display cells right-aligned
sty_numeric <- createStyle(
  halign = "right",
  valign = "center"
)

# Sheet title style (large, bold, primary colour font)
sty_title <- createStyle(
  fontSize = 14,
  textDecoration = "bold",
  fontColour = color_palette["primary"],
  halign = "left"
)

# Footnote style (small, italic, grey)
sty_footnote <- createStyle(
  fontSize = 9,
  fontColour = "#666666",
  textDecoration = "italic"
)


# ---- Step 3: Helper – write a formatted table to a sheet ------------------
# Places a bold title, the data frame, and an optional footnote.
# Returns the next empty row number after the block.

write_table_block <- function(
  wb,
  sheet,
  df,
  title,
  footnote = NULL,
  start_row = 1,
  col_offset = 1,
  category_col = NULL
) {
  n_col <- ncol(df)
  n_row <- nrow(df)

  # Title
  writeData(wb, sheet, x = title, startRow = start_row, startCol = col_offset)
  addStyle(wb, sheet, sty_title, rows = start_row, cols = col_offset)
  mergeCells(
    wb,
    sheet,
    rows = start_row,
    cols = col_offset:(col_offset + n_col - 1)
  )

  # Column header row
  header_row <- start_row + 1
  writeData(
    wb,
    sheet,
    x = df,
    startRow = header_row,
    startCol = col_offset,
    headerStyle = sty_header_primary
  )

  # Alternate body row shading
  for (i in seq_len(n_row)) {
    sty <- if (i %% 2 == 0) sty_body_alt else sty_body
    data_row <- header_row + i
    addStyle(
      wb,
      sheet,
      sty,
      rows = data_row,
      cols = col_offset:(col_offset + n_col - 1),
      gridExpand = TRUE
    )
    # Right-align all columns except the first two (category / characteristic)
    if (n_col > 2) {
      addStyle(
        wb,
        sheet,
        sty_numeric,
        rows = data_row,
        cols = (col_offset + 2):(col_offset + n_col - 1),
        gridExpand = TRUE
      )
    }
  }

  # Category sub-header rows (navy highlight)
  if (!is.null(category_col) && category_col %in% names(df)) {
    category_rows <- which(!duplicated(df[[category_col]]))
    for (r in category_rows) {
      addStyle(
        wb,
        sheet,
        sty_header_secondary,
        rows = header_row + r,
        cols = col_offset:(col_offset + n_col - 1),
        gridExpand = TRUE
      )
    }
  }

  # Auto column widths (openxlsx approximation)
  setColWidths(
    wb,
    sheet,
    cols = col_offset:(col_offset + n_col - 1),
    widths = "auto"
  )

  # Optional footnote
  next_row <- header_row + n_row + 1
  if (!is.null(footnote)) {
    writeData(
      wb,
      sheet,
      x = footnote,
      startRow = next_row + 1,
      startCol = col_offset
    )
    addStyle(wb, sheet, sty_footnote, rows = next_row + 1, cols = col_offset)
    next_row <- next_row + 2
  }

  invisible(next_row + 1) # return next available row
}


# ---- Step 4: Create workbook -----------------------------------------------

message("[06] Creating workbook ...")

wb <- createWorkbook()

# Global workbook options
modifyBaseFont(wb, fontSize = 11, fontName = "Calibri")


# ============================================================
# SHEET 1 – Table 1: Patient Funnel
# ============================================================

message("[06] Writing Sheet 1: Table 1 ...")

addWorksheet(
  wb,
  sheetName = "Table 1 - Funnel",
  tabColour = color_palette["primary"]
)

# Display columns: description + formatted count + % of total + % of diagnosed
tbl1_display <- tbl1 |>
  select(
    `Step` = row,
    `Description` = description,
    `N` = n_display,
    `% of Total Population` = pct_of_total,
    `% of Diagnosed Population` = pct_of_dx_pop
  ) |>
  mutate(across(starts_with("%"), ~ ifelse(is.na(.x), "—", paste0(.x, "%"))))

write_table_block(
  wb,
  "Table 1 - Funnel",
  df = tbl1_display,
  title = "Table 1. Patient Funnel – Study Population Attrition",
  footnote = paste0(
    "Notes: Index date = first recorded Psoriasis or Atopic Dermatitis diagnosis ",
    "(ICD-10 L-chapter codes, event year ≥2016). Cohort assigned by condition at first diagnosis."
  ),
  start_row = 2
)

freezePane(wb, "Table 1 - Funnel", firstRow = TRUE)


# ============================================================
# SHEET 2 – Table 2: Demographics + Figures 2a & 2b
# ============================================================

message("[06] Writing Sheet 2: Table 2 + figures ...")

addWorksheet(
  wb,
  sheetName = "Table 2 - Demographics",
  tabColour = color_palette["secondary"]
)

next_row <- write_table_block(
  wb,
  "Table 2 - Demographics",
  df = tbl2,
  title = "Table 2. Patient Demographics Stratified by Cohort",
  footnote = paste0(
    "Notes: Index age = year of index diagnosis minus year of birth. ",
    "Sex coded as per V_UK_PERSON.gender_code; verify coding with uk-dictionary.xlsx. ",
    "IQR = interquartile range."
  ),
  start_row = 2,
  category_col = "Category"
)

# Embed Figure 2a (age density) below the table
insertImage(
  wb,
  "Table 2 - Demographics",
  file = "output/figures/fig2a_age_density.png",
  startRow = next_row + 1,
  startCol = 1,
  width = 8,
  height = 5,
  units = "in"
)

# Embed Figure 2b (age group bars) to the right of Figure 2a
insertImage(
  wb,
  "Table 2 - Demographics",
  file = "output/figures/fig2b_age_group_bar.png",
  startRow = next_row + 1,
  startCol = 10,
  width = 8,
  height = 5,
  units = "in"
)

freezePane(wb, "Table 2 - Demographics", firstRow = TRUE)


# ============================================================
# SHEET 3 – Table 3a: First Treatment (All) + Figure 3a
# ============================================================

message("[06] Writing Sheet 3: Table 3a (all patients) + figure ...")

addWorksheet(
  wb,
  sheetName = "Table 3a - Treatment",
  tabColour = color_palette["success"]
)

next_row <- write_table_block(
  wb,
  "Table 3a - Treatment",
  df = tbl3a,
  title = "Table 3a. First Dermatological Treatment on or After Index Diagnosis – All Patients",
  footnote = paste0(
    "Notes: Treatment scope defined by ATC codes in codelist.xlsx (rx sheet). ",
    "Column % = N / total cohort patients (including those with no treatment). ",
    "'No treatment recorded' includes patients with no qualifying prescription on or after index date."
  ),
  start_row = 2
)

insertImage(
  wb,
  "Table 3a - Treatment",
  file = "output/figures/fig3a_first_treatment.png",
  startRow = next_row + 1,
  startCol = 1,
  width = 9,
  height = 6,
  units = "in"
)

freezePane(wb, "Table 3a - Treatment", firstRow = TRUE)


# ============================================================
# SHEET 4 – Table 3b: First Treatment (Pediatric) + Figure 3b
# ============================================================

message("[06] Writing Sheet 4: Table 3b (pediatric) + figure ...")

addWorksheet(
  wb,
  sheetName = "Table 3b - Treatment Ped",
  tabColour = color_palette["success"]
)

next_row <- write_table_block(
  wb,
  "Table 3b - Treatment Ped",
  df = tbl3b,
  title = "Table 3b. First Dermatological Treatment on or After Index Diagnosis – Pediatric (Index Age <18)",
  footnote = paste0(
    "Notes: Pediatric population defined as index age <18 years. ",
    "Treatment scope defined by ATC codes in codelist.xlsx (rx sheet). ",
    "Column % = N / total pediatric cohort patients (including those with no treatment). ",
    "'No treatment recorded' includes patients with no qualifying prescription on or after index date."
  ),
  start_row = 2
)

insertImage(
  wb,
  "Table 3b - Treatment Ped",
  file = "output/figures/fig3b_first_treatment_ped.png",
  startRow = next_row + 1,
  startCol = 1,
  width = 9,
  height = 6,
  units = "in"
)

freezePane(wb, "Table 3b - Treatment Ped", firstRow = TRUE)


# ============================================================
# SHEET 5 – Table 4a: Time to First Referral (All) + Figure 4a
# ============================================================

message("[06] Writing Sheet 5: Table 4a (all patients) + figure ...")

addWorksheet(
  wb,
  sheetName = "Table 4a - Referral",
  tabColour = color_palette["accent"]
)

next_row <- write_table_block(
  wb,
  "Table 4a - Referral",
  df = tbl4a,
  title = "Table 4a. Time to First Referral (Days) by Cohort and First Treatment – All Patients",
  footnote = paste0(
    "Notes: Referral codes from possible_referral_codes.xlsx (dermatology referral codes). ",
    "Only referrals on or after index diagnosis date are included. ",
    "Referral rate denominator = all patients in cohort. ",
    "Continuous statistics exclude patients without a referral. ",
    "IQR = interquartile range."
  ),
  start_row = 2
)

insertImage(
  wb,
  "Table 4a - Referral",
  file = "output/figures/fig4a_referral.png",
  startRow = next_row + 1,
  startCol = 1,
  width = 11,
  height = 7,
  units = "in"
)

freezePane(wb, "Table 4a - Referral", firstRow = TRUE)


# ============================================================
# SHEET 6 – Table 4b: Time to First Referral (Pediatric) + Figure 4b
# ============================================================

message("[06] Writing Sheet 6: Table 4b (pediatric) + figure ...")

addWorksheet(
  wb,
  sheetName = "Table 4b - Referral Ped",
  tabColour = color_palette["accent"]
)

next_row <- write_table_block(
  wb,
  "Table 4b - Referral Ped",
  df = tbl4b,
  title = "Table 4b. Time to First Referral (Days) by Cohort and First Treatment – Pediatric (Index Age <18)",
  footnote = paste0(
    "Notes: Pediatric population defined as index age <18 years. ",
    "Referral codes from possible_referral_codes.xlsx (dermatology referral codes). ",
    "Only referrals on or after index diagnosis date are included. ",
    "Referral rate denominator = all pediatric patients in cohort. ",
    "Continuous statistics exclude patients without a referral. ",
    "IQR = interquartile range."
  ),
  start_row = 2
)

insertImage(
  wb,
  "Table 4b - Referral Ped",
  file = "output/figures/fig4b_referral_ped.png",
  startRow = next_row + 1,
  startCol = 1,
  width = 11,
  height = 7,
  units = "in"
)

freezePane(wb, "Table 4b - Referral Ped", firstRow = TRUE)


# ============================================================
# SHEET 5 – Table 5: Time to Vtama Switch + Figure 5 (Sankey)
# ============================================================

# message("[06] Writing Sheet 5: Table 5 + Sankey figure ...")

# addWorksheet(
#   wb,
#   sheetName = "Table 5 - Vtama Switch",
#   tabColour = color_palette["accent"]
# )

# next_row <- write_table_block(
#   wb,
#   "Table 5 - Vtama Switch",
#   df = tbl5,
#   title = "Table 5. Time from First Treatment to Switch to Tapinarof (Vtama, ATC D05AX27)",
#   footnote = paste0(
#     "Notes: Switchers = patients with ≥1 Vtama Rx on/after index date who had a qualifying ",
#     "prior study drug Rx that preceded their first Vtama Rx. ",
#     "% denominator = all patients with ≥1 Vtama Rx in that cohort (including Vtama-naive starters). ",
#     "Cell format: N (column %) / Median [IQR] months from first treatment to first Vtama Rx. ",
#     "IQR = interquartile range. mo = months (1 month = 30.44 days)."
#   ),
#   start_row = 2
# )

# # Embed Figure 5 (alluvial/Sankey) below the table
# insertImage(
#   wb,
#   "Table 5 - Vtama Switch",
#   file       = "output/figures/fig5_vtama_sankey.png",
#   startRow   = next_row + 1,
#   startCol   = 1,
#   width      = 9,
#   height     = 6,
#   units      = "in"
# )

# freezePane(wb, "Table 5 - Vtama Switch", firstRow = TRUE)

# ============================================================
# SHEET 6 – Appendix: Full Project Codelist
# ============================================================

# ---- Step 5: Build combined codelist data frame ----------------------------
# Two sources:
#   codes_dx  – diagnostic codes (collected from Snowflake V_UK_CODELIST in 00_global.R)
#   codes_rx  – treatment/product codes (codelist.xlsx "rx" sheet joined to product)

message("[06] Building Appendix codelist ...")

# Diagnostic codes: one row per code, labelled with condition
codelist_dx <- codes_dx |>
  transmute(
    `Code Type` = "Diagnostic",
    `Code` = code,
    `Code Group` = code_group,
    `Label` = label,
    `Condition / Drug Class` = condition
  ) |>
  arrange(`Condition / Drug Class`, `Code Group`, `Code`)

# Treatment codes: prefer product_name from the product table join if available,
# fall back to the medication label from the rx sheet otherwise.
rx_label_col <- if ("product_name" %in% names(codes_rx)) {
  "product_name"
} else {
  "medication"
}

codelist_rx <- codes_rx |>
  transmute(
    `Code Type` = "Treatment (Rx)",
    `Code` = atc_code,
    `Code Group` = "ATC",
    `Label` = .data[[rx_label_col]],
    `Condition / Drug Class` = medication
  ) |>
  distinct() |>
  arrange(`Condition / Drug Class`, `Code`)

# Stack into one appendix table; Diagnostic codes first, then Rx
codelist_appendix <- bind_rows(codelist_dx, codelist_rx)

message(glue(
  "[06] Codelist: {nrow(codelist_dx)} diagnostic code(s), ",
  "{nrow(codelist_rx)} treatment code(s)"
))

# ---- Write Sheet 7 ---------------------------------------------------------

message("[06] Writing Sheet 7: Appendix - Codelist ...")

addWorksheet(
  wb,
  sheetName = "Appendix - Codelist",
  tabColour = color_palette["black"]
)

write_table_block(
  wb,
  "Appendix - Codelist",
  df = codelist_appendix,
  title = "Appendix. Project Codelist – All Diagnostic and Treatment Codes",
  footnote = paste0(
    "Sources: Diagnostic codes from V_UK_CODELIST (list_code = 'diagnostic_code', ",
    "ICD-10 L-chapter, labels matching 'psoriasis' or 'dermatitis', excluding family history). ",
    "Treatment codes from codelist.xlsx (rx sheet) joined to V_UK_PRODUCT via ATC code. ",
    "Code Group = ICD-10 chapter/block for diagnostic codes; 'ATC' for treatment codes."
  ),
  start_row = 2,
  category_col = "Code Type"
)

freezePane(wb, "Appendix - Codelist", firstRow = TRUE)


# ---- Step 6: Save workbook -------------------------------------------------

message("[06] Saving workbook to output/results.xlsx ...")

saveWorkbook(wb, "output/results.xlsx", overwrite = TRUE)

message("[06] Complete. Publication-ready workbook saved: output/results.xlsx")
message(
  "[06] Sheets: 'Table 1 - Funnel', 'Table 2 - Demographics', ",
  "'Table 3a - Treatment', 'Table 3b - Treatment Ped', ",
  "'Table 4a - Referral', 'Table 4b - Referral Ped', ",
  "'Appendix - Codelist'"
)
