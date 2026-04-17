source("01_patpop.R")

# Continuous summary ----------------------------
age_summary <- dx_patients %>%
  summarise(
    n = sum(!is.na(index_age)),
    mean = mean(index_age, na.rm = TRUE),
    sd = sd(index_age, na.rm = TRUE),
    median = median(index_age, na.rm = TRUE),
    p25 = quantile(index_age, 0.25, na.rm = TRUE),
    p75 = quantile(index_age, 0.75, na.rm = TRUE),
    min = min(index_age, na.rm = TRUE),
    max = max(index_age, na.rm = TRUE)
  ) %>%
  mutate(across(where(is.numeric), ~ round(.x, 1)))

age_summary_grob <- tableGrob(
  age_summary,
  rows = NULL,
  theme = ttheme_minimal(
    base_size = 9,
    colhead = list(fg_params = list(fontface = "bold")),
    core = list(
      fg_params = list(hjust = 1, x = 0.95)
    )
  )
)

p1 <- ggplot(dx_patients, aes(x = index_age)) +
  geom_histogram(
    aes(y = after_stat(density)),
    bins = 30,
    fill = "grey85",
    color = "black",
    linewidth = 0.3
  ) +
  geom_density(
    linewidth = 1,
    color = "steelblue"
  ) +
  annotation_custom(
    grob = age_summary_grob,
    xmin = 100,
    xmax = 0.03,
    ymin = Inf,
    ymax = 0.03
  ) +
  coord_cartesian(clip = "off") +
  labs(
    title = "Distribution of Index Age",
    x = "Index Age (years)",
    y = "Density"
  )

# Grouped summary-----------------------------------------
age_tbl <- dx_patients %>%
  count(index_age_group) %>%
  mutate(
    percent = scales::percent(n / sum(n), accuracy = 0.1)
  )

age_table_grob <- tableGrob(
  age_tbl,
  rows = NULL,
  theme = ttheme_minimal(
    base_size = 9,
    core = list(fg_params = list(hjust = 1, x = 0.95)),
    colhead = list(fg_params = list(fontface = "bold"))
  )
)

p2 <- ggplot(dx_patients, aes(x = index_age_group)) +
  geom_bar(
    fill = "steelblue",
    color = "black",
    width = 0.7
  ) +
  annotation_custom(
    grob = age_table_grob,
    xmin = 3.5,
    xmax = 5.5,
    ymin = Inf,
    ymax = 115000
  ) +
  labs(
    title = "Distribution of Index Age Groups",
    x = "Index Age Group",
    y = "Number of Patients"
  ) +
  coord_cartesian(clip = "off")

# Output all to consistently-sized .png files ----
ggsave("fig1_index_age_distribution.png", plot = p1, width = 8, height = 6, dpi = 300)
ggsave("fig2_index_age_groups.png",        plot = p2, width = 8, height = 6, dpi = 300)
