# ============================================================
# STUDY:   Psoriasis (PSO) and Atopic Dermatitis (AD)
#          Dermatology Descriptive Analysis
# PROGRAM: 02_demographics.R
# PURPOSE: Build Table 2 (demographics stratified by cohort)
#          and produce associated index-age figures.
#
# INPUT:   output/data/dx_patients.rds  (from derm_01_population.R)
# OUTPUT:
#   output/data/tbl2.rds
#   output/figures/fig2a_age_density.png
#   output/figures/fig2b_age_group_bar.png
# ============================================================

# source("00_global.R")

dx_patients <- readRDS("output/data/dx_patients.rds")


# ---- Step 1: Cohort Ns for column headers ----------------------------------
# These are used to label the stratified columns (e.g., "Psoriasis (N=12,345)").

cohort_n <- dx_patients |>
  count(cohort_label) |>
  deframe() # named integer vector: Psoriasis = X, Atopic Dermatitis = Y

col_pso <- glue("Psoriasis\n(N={format(cohort_n['Psoriasis'], big.mark=',')})")
col_ad <- glue(
  "Atopic Dermatitis\n(N={format(cohort_n['Atopic Dermatitis'], big.mark=',')})"
)


# ---- Step 2: Sex distribution by cohort ------------------------------------

message("[02] Calculating sex distribution ...")

sex_tbl <- dx_patients |>
  group_by(cohort_label, sex) |>
  summarise(n = n(), .groups = "drop") |>
  group_by(cohort_label) |>
  mutate(pct = round(n / sum(n) * 100, 1)) |>
  ungroup() |>
  mutate(display = glue("{format(n, big.mark=',')} ({pct}%)")) |>
  select(cohort_label, sex, display) |>
  pivot_wider(
    names_from = cohort_label,
    values_from = display,
    values_fill = "0 (0.0%)"
  ) |>
  rename(Characteristic = sex) |>
  mutate(Category = "Sex", .before = 1)


# ---- Step 3: Index age – continuous summary by cohort ----------------------

message("[02] Summarising index age (continuous) ...")

age_cont <- dx_patients |>
  group_by(cohort_label) |>
  summarise(
    n = sum(!is.na(index_age)),
    mean = round(mean(index_age, na.rm = TRUE), 1),
    sd = round(sd(index_age, na.rm = TRUE), 1),
    median = round(median(index_age, na.rm = TRUE), 1),
    q1 = round(quantile(index_age, 0.25, na.rm = TRUE), 1),
    q3 = round(quantile(index_age, 0.75, na.rm = TRUE), 1),
    min = min(index_age, na.rm = TRUE),
    max = max(index_age, na.rm = TRUE),
    .groups = "drop"
  ) |>
  mutate(
    `Mean (SD)` = glue("{mean} ({sd})"),
    `Median [IQR]` = glue("{median} [{q1}–{q3}]"),
    `Range (Min–Max)` = glue("{min}–{max}")
  ) |>
  select(cohort_label, `Mean (SD)`, `Median [IQR]`, `Range (Min–Max)`) |>
  pivot_longer(
    cols = -cohort_label,
    names_to = "Characteristic",
    values_to = "display"
  ) |>
  pivot_wider(names_from = cohort_label, values_from = display) |>
  mutate(Category = "Index Age (years)", .before = 1)


# ---- Step 4: Index age group distribution by cohort -----------------------

message("[02] Summarising index age groups ...")

age_grp <- dx_patients |>
  group_by(cohort_label, index_age_group) |>
  summarise(n = n(), .groups = "drop") |>
  group_by(cohort_label) |>
  mutate(pct = round(n / sum(n) * 100, 1)) |>
  ungroup() |>
  mutate(display = glue("{format(n, big.mark=',')} ({pct}%)")) |>
  select(cohort_label, index_age_group, display) |>
  pivot_wider(
    names_from = cohort_label,
    values_from = display,
    values_fill = "0 (0.0%)"
  ) |>
  rename(Characteristic = index_age_group) |>
  mutate(
    Characteristic = as.character(Characteristic),
    Category = "Index Age Group",
    .before = 1
  )


# ---- Step 5: Index year distribution by cohort ----------------------------

message("[02] Summarising index year ...")

yr_tbl <- dx_patients |>
  group_by(cohort_label, index_year) |>
  summarise(n = n(), .groups = "drop") |>
  group_by(cohort_label) |>
  mutate(pct = round(n / sum(n) * 100, 1)) |>
  ungroup() |>
  mutate(display = glue("{format(n, big.mark=',')} ({pct}%)")) |>
  select(cohort_label, index_year, display) |>
  pivot_wider(
    names_from = cohort_label,
    values_from = display,
    values_fill = "0 (0.0%)"
  ) |>
  rename(Characteristic = index_year) |>
  mutate(
    Characteristic = as.character(Characteristic),
    Category = "Year of Index Diagnosis",
    .before = 1
  )


# ---- Step 6: Assemble Table 2 ---------------------------------------------
# Long-format with Category / Characteristic / [cohort columns]

message("[02] Assembling Table 2 ...")

tbl2 <- bind_rows(sex_tbl, age_cont, age_grp, yr_tbl) |>
  # Rename cohort columns to include N in header
  rename_with(
    ~ case_when(
      .x == "Psoriasis" ~ col_pso,
      .x == "Atopic Dermatitis" ~ col_ad,
      TRUE ~ .x
    )
  )

print(tbl2)


# ---- Step 7: Figure 2a – Index age density by cohort ----------------------
# Overlaid density curves; summary statistics table embedded bottom-right.

message("[02] Building Figure 2a: age density by cohort ...")

age_summary_grob_data <- dx_patients |>
  group_by(cohort_label) |>
  summarise(
    N = n(),
    Mean = round(mean(index_age, na.rm = TRUE), 1),
    SD = round(sd(index_age, na.rm = TRUE), 1),
    Median = round(median(index_age, na.rm = TRUE), 1),
    .groups = "drop"
  ) |>
  rename(Cohort = cohort_label)

age_summary_grob <- tableGrob(
  age_summary_grob_data,
  rows = NULL,
  theme = ttheme_minimal(
    base_size = 8,
    colhead = list(fg_params = list(fontface = "bold")),
    core = list(fg_params = list(hjust = 1, x = 0.95))
  )
)

fig2a <- ggplot(
  dx_patients,
  aes(x = index_age, fill = cohort_label, color = cohort_label)
) +
  geom_density(alpha = 0.35, linewidth = 0.9) +
  annotation_custom(
    grob = age_summary_grob,
    xmin = Inf,
    xmax = Inf,
    ymin = Inf,
    ymax = Inf # top-right; adjust if needed
  ) +
  coord_cartesian(clip = "off") +
  scale_fill_manual(values = cohort_colors) +
  scale_color_manual(values = cohort_colors) +
  labs(
    title = "Distribution of Index Age by Cohort",
    subtitle = "First recorded diagnosis year ≥2016",
    x = "Index Age (years)",
    y = "Density",
    fill = NULL,
    color = NULL
  ) +
  theme_minimal(base_size = 12) +
  theme(
    legend.position = "bottom",
    plot.title = element_text(face = "bold"),
    panel.grid.minor = element_blank()
  )

ggsave(
  "output/figures/fig2a_age_density.png",
  fig2a,
  width = 8,
  height = 5,
  dpi = 300,
  bg = "white"
)
message("[02] Saved: output/figures/fig2a_age_density.png")


# ---- Step 8: Figure 2b – Index age group bar chart by cohort --------------
# Side-by-side bars; count labels printed above each bar.

message("[02] Building Figure 2b: age group bar chart by cohort ...")

age_grp_plot <- dx_patients |>
  filter(!is.na(index_age_group)) |>
  group_by(cohort_label, index_age_group) |>
  summarise(n = n(), .groups = "drop") |>
  group_by(cohort_label) |>
  mutate(pct = round(n / sum(n) * 100, 1)) |>
  ungroup()

fig2b <- ggplot(
  age_grp_plot,
  aes(x = index_age_group, y = n, fill = cohort_label)
) +
  geom_col(
    position = position_dodge(width = 0.8),
    color = "black",
    linewidth = 0.25,
    width = 0.75
  ) +
  geom_text(
    aes(label = glue("{pct}%")),
    position = position_dodge(width = 0.8),
    vjust = -0.4,
    size = 3
  ) +
  scale_fill_manual(values = cohort_colors) +
  scale_y_continuous(
    labels = label_comma(),
    expand = expansion(mult = c(0, 0.12))
  ) +
  labs(
    title = "Index Age Group by Cohort",
    subtitle = "First recorded diagnosis year ≥2016",
    x = "Age Group at Index Diagnosis",
    y = "Number of Patients",
    fill = NULL
  ) +
  theme_minimal(base_size = 12) +
  theme(
    legend.position = "bottom",
    plot.title = element_text(face = "bold"),
    panel.grid.minor = element_blank(),
    panel.grid.major.x = element_blank()
  )

ggsave(
  "output/figures/fig2b_age_group_bar.png",
  fig2b,
  width = 8,
  height = 5,
  dpi = 300,
  bg = "white"
)
message("[02] Saved: output/figures/fig2b_age_group_bar.png")


# ---- Step 9: Save Table 2 -------------------------------------------------

saveRDS(tbl2, "output/data/tbl2.rds")
message("[02] Complete. Saved: output/data/tbl2.rds")
