source("00_global.R")

# Table 1. Attrition ----
## Should have 4 rows
## 1. Total observable patients in the UK
## 2. Number of patients with a recorded diagnosis code for Atopic Dermatitis or Psoriasis (only first diagnosis considered)
##     2a. Atopic Dermatitis
##     2b. Psoriasis

# Table 2. First treatment on or after date of diagnosis ----
## Table should have one row for each of the treatments in codes_rx grouped by the medication column, stratified by first diagnosis type (1 = atopic dermatitis, 2 = psoriasis).
## Values to be shown are counts for each medication and the column % of each

# Table 3. Time to First Referral ----
## Table should report Time to First Referral in days, stratified by first diagnosis type.
## Values to be reported are count, mean, standard deviation, median, p25, p75, min, and max.

# Output to Excel ----
## One table per sheet to an excel file called "raw_results.xlsx"
