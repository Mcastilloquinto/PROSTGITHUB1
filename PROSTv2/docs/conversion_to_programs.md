# Conversion of the include modules to programs: what became global, what stayed local

- literal names: 507; global 336, local 171
- dynamic names (built from other macros): 147; global 144

## Lines the parser could not balance

- none

## Dynamic names

| name | status | assigned in | read in |
|---|---|---|---|
| `*` | global (broad) | load/load_scenario.do |  |
| `*_*` | global (broad) | load/rules_dc.do | load/rules_db.do, load/rules_dc.do |
| `affiliate_sim*` | global | sim/retirees_to_pensioners.do | report/affiliate_export.do, sim/retirees_to_pensioners.do |
| `affiliates*` | global | load/new_affiliate_pool.do | load/new_affiliate_pool.do, sim/new_affiliates.do |
| `cdf_*_*` | global | setup/baseyear_affiliates.do | setup/baseyear_affiliates.do, sim/new_affiliates.do |
| `cdf_*_10` | global | setup/baseyear_affiliates.do |  |
| `chart_exit_*` | global | sim/retirees_to_pensioners.do | sim/retirees_to_pensioners.do |
| `chart_newret_*` | global | report/pensioner_inyear.do | report/pensioner_inyear.do |
| `chart_stock_*` | global | report/pensioner_inyear.do | report/pensioner_inyear.do |
| `db_*` | global | blocks/year_params_db.do, load/rules_db.do, pens/year_params.do | load/rules_db.do |
| `db_*_*` | global | load/rules_db.do | blocks/year_params_db.do, pens/year_params.do |
| `db_*_*_*` | global | load/rules_db.do | load/rules_db.do |
| `db_accrual_max_*_*` | global |  | blocks/year_params_db.do |
| `db_accrual_rate_*_*` | global |  | blocks/year_params_db.do |
| `db_accrual_rate_post_*` | global |  | blocks/year_params_db.do |
| `db_accrual_reform_year_*` | global |  | blocks/year_params_db.do |
| `db_admin_cost_share_*` | global |  | report/financing.do |
| `db_alpha1_*` | global |  | blocks/year_params_db.do, pens/year_params.do |
| `db_alpha2_*` | global |  | blocks/year_params_db.do, pens/year_params.do |
| `db_alpha3_*` | global |  | blocks/year_params_db.do, pens/year_params.do |
| `db_contrib_rate_er_paid_*` | global |  | report/financing.do |
| `db_contrib_stop_service_*` | global |  | blocks/year_params_db.do |
| `db_contribution_rate_ee_*` | global |  | blocks/year_params_db.do, report/affiliate_inyear.do, report/financing.do |
| `db_contribution_rate_er_*` | global |  | blocks/year_params_db.do, report/affiliate_inyear.do, report/financing.do |
| `db_discount_rate_*` | global |  | blocks/year_params_db.do |
| `db_early_penalty_*_*` | global |  | blocks/year_params_db.do |
| `db_early_service_years_*` | global |  | blocks/year_params_db.do |
| `db_late_bonus_*_*` | global |  | blocks/year_params_db.do |
| `db_lumpsum_flag_*` | global |  | blocks/year_params_db.do |
| `db_lumpsum_interest_rate_*` | global |  | blocks/year_params_db.do |
| `db_max_covered_*` | global |  | blocks/year_params_db.do |
| `db_maxpen_age_scale_*` | global |  | blocks/year_params_db.do |
| `db_maxpen_age_threshold_*` | global |  | blocks/year_params_db.do |
| `db_maxpen_yos_scale_*` | global |  | blocks/year_params_db.do |
| `db_maxpen_yos_threshold_*` | global |  | blocks/year_params_db.do |
| `db_min_covered_*` | global |  | blocks/year_params_db.do |
| `db_min_service_req_*_*` | global |  | blocks/year_params_db.do |
| `db_minpen_adj1_*` | global |  | blocks/year_params_db.do |
| `db_minpen_adj2_*` | global |  | blocks/year_params_db.do |
| `db_minpen_age_*` | global |  | blocks/year_params_db.do |
| `db_minpen_age_lvl_*` | global |  | blocks/year_params_db.do |
| `db_minpen_age_max_*` | global |  | blocks/year_params_db.do |
| `db_minpen_age_pct_*` | global |  | blocks/year_params_db.do |
| `db_minpen_age_step_*` | global |  | blocks/year_params_db.do |
| `db_minpen_base_*` | global |  | blocks/year_params_db.do |
| `db_minpen_index_wage_*` | global |  | blocks/year_params_db.do |
| `db_minpen_refwage_*` | global |  | blocks/year_params_db.do |
| `db_minpen_wage_lvl_*` | global |  | blocks/year_params_db.do |
| `db_minpen_wage_pct_*` | global |  | blocks/year_params_db.do |
| `db_minpen_wage_step_*` | global |  | blocks/year_params_db.do |
| `db_minpen_yos_*` | global |  | blocks/year_params_db.do |
| `db_minpen_yos_lvl_*` | global |  | blocks/year_params_db.do |
| `db_minpen_yos_max_*` | global |  | blocks/year_params_db.do |
| `db_minpen_yos_pct_*` | global |  | blocks/year_params_db.do |
| `db_minpen_yos_step_*` | global |  | blocks/year_params_db.do |
| `db_mpi_anchor_coeff_*` | global |  | blocks/year_params_db.do |
| `db_mpi_inflation_coeff_*` | global |  | blocks/year_params_db.do |
| `db_mpi_realwage_coeff_*` | global |  | blocks/year_params_db.do |
| `db_pay_periods_*` | global |  | blocks/year_params_db.do, pens/year_params.do, report/charts.do, report/financing.do |
| `db_pension_max_*` | global |  | blocks/year_params_db.do |
| `db_policy_nbrackets_*` | global | load/rules_db.do | blocks/year_params_db.do, load/rules_db.do |
| `db_ref_wage_n_*` | global |  | blocks/year_params_db.do |
| `db_retage_early_female_*` | global |  | blocks/year_params_db.do |
| `db_retage_early_male_*` | global |  | blocks/year_params_db.do |
| `db_retage_female_*` | global |  | blocks/year_params_db.do |
| `db_retage_male_*` | global |  | blocks/year_params_db.do, report/charts.do |
| `db_revalor_anchor_coeff_*` | global |  | blocks/year_params_db.do |
| `db_revalor_inflation_coeff_*` | global |  | blocks/year_params_db.do |
| `db_revalor_realwage_coeff_*` | global |  | blocks/year_params_db.do |
| `db_standard_rate_*_*` | global |  | blocks/year_params_db.do |
| `db_surv_child_end_age_*` | global |  | load/rules_db.do |
| `db_surv_child_student_age_*` | global | load/rules_db.do | load/rules_db.do |
| `db_surv_family_cap_*` | global | load/rules_db.do | load/rules_db.do |
| `db_surv_grant_flag_*` | global | load/rules_db.do | load/rules_db.do |
| `db_surv_grant_months_*` | global | load/rules_db.do | load/rules_db.do |
| `db_surv_pct_child_*` | global | load/rules_db.do | load/rules_db.do |
| `db_surv_spouse_min_age_*` | global | load/rules_db.do | load/rules_db.do |
| `db_surv_spouse_temp_years_*` | global | load/rules_db.do | load/rules_db.do |
| `db_thresh_*_*` | global |  | blocks/year_params_db.do |
| `db_too_old_to_retire_*` | global |  | blocks/year_params_db.do |
| `dc_*_*` | global | load/rules_dc.do | load/rules_dc.do |
| `dc_annuity_indexed_*` | global |  | blocks/funded_dc.do |
| `dc_annuity_rate_*` | global |  | blocks/funded_dc.do |
| `dc_employee_*_*_*` | global | load/rules_dc.do | load/rules_dc.do |
| `dc_employee_nbrackets_*` | global | load/rules_dc.do | blocks/funded_dc.do, load/rules_dc.do |
| `dc_employee_rate_*` | global |  | blocks/year_params_dc.do |
| `dc_employee_rate_*_*` | global |  | blocks/funded_dc.do |
| `dc_employee_thresh_*_*` | global |  | blocks/funded_dc.do |
| `dc_employer_*_*_*` | global | load/rules_dc.do | load/rules_dc.do |
| `dc_employer_nbrackets_*` | global | load/rules_dc.do | blocks/funded_dc.do, load/rules_dc.do |
| `dc_employer_rate_*` | global |  | blocks/year_params_dc.do |
| `dc_employer_rate_*_*` | global |  | blocks/funded_dc.do |
| `dc_employer_thresh_*_*` | global |  | blocks/funded_dc.do |
| `dc_fees_flat_*` | global |  | blocks/funded_dc.do |
| `dc_fees_mer_*` | global |  | blocks/funded_dc.do |
| `dc_gov_*_*_*` | global | load/rules_dc.do | load/rules_dc.do |
| `dc_gov_nbrackets_*` | global | load/rules_dc.do | blocks/funded_dc.do, load/rules_dc.do |
| `dc_gov_subsidy_*_*` | global |  | blocks/funded_dc.do |
| `dc_gov_thresh_*_*` | global |  | blocks/funded_dc.do |
| `dc_government_rate_*` | global |  | blocks/year_params_dc.do |
| `dc_max_covered_*` | global |  | blocks/year_params_dc.do |
| `dc_maxpen_age_scale_*` | global |  | blocks/year_params_dc.do |
| `dc_maxpen_age_threshold_*` | global |  | blocks/year_params_dc.do |
| `dc_maxpen_yos_scale_*` | global |  | blocks/year_params_dc.do |
| `dc_maxpen_yos_threshold_*` | global |  | blocks/year_params_dc.do |
| `dc_min_covered_*` | global |  | blocks/year_params_dc.do |
| `dc_min_service_req_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_adj1_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_adj2_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_age_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_age_lvl_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_age_max_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_age_pct_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_age_step_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_base_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_refwage_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_wage_lvl_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_wage_pct_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_wage_step_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_yos_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_yos_lvl_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_yos_max_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_yos_pct_*` | global |  | blocks/year_params_dc.do |
| `dc_minpen_yos_step_*` | global |  | blocks/year_params_dc.do |
| `dc_pension_max_*` | global |  | blocks/year_params_dc.do |
| `dc_retage_early_female_*` | global |  | blocks/year_params_dc.do |
| `dc_retage_early_male_*` | global |  | blocks/year_params_dc.do |
| `dc_retage_female_*` | global |  | blocks/year_params_dc.do |
| `dc_retage_male_*` | global |  | blocks/year_params_dc.do |
| `dc_return_gross_*` | global |  | blocks/funded_dc.do |
| `dc_selfemp_*_*_*` | global | load/rules_dc.do | load/rules_dc.do |
| `dc_selfemp_nbrackets_*` | global | load/rules_dc.do | load/rules_dc.do |
| `dc_selfemployed_rate_*` | global |  | blocks/year_params_dc.do |
| `emp_rate_target_*` | global | load/labour_market.do | sim/roll_forward.do |
| `has_surv_act_*` | global | blocks/survivors_of_active_members.do | sim/retirees_to_pensioners.do |
| `jc_retage_max_*` | global | load/models_and_tables.do | sim/retirement.do |
| `pensioners*` | global | sim/retirees_to_pensioners.do | pens/append_new_pensions.do, sim/retirees_to_pensioners.do |
| `pidx_*` | global | load/wage_growth.do | load/wage_growth.do, report/affiliate_inyear.do, report/charts.do |
| `rollupA_*` | local |  | report/pensioner_inyear.do |
| `rollupB_*` | local |  | report/pensioner_inyear.do |
| `rollup_*` | local |  | report/affiliate_inyear.do |
| `surv_act*` | global | blocks/survivors_of_active_members.do | blocks/survivors_of_active_members.do, sim/retirees_to_pensioners.do |
| `surv_pen*` | global | pens/mortality_and_survivors.do | pens/mortality_and_survivors.do |
| `turnover_*` | global | load/labour_market.do | sim/roll_forward.do |
| `wf_growth_*` | global | load/labour_market.do | sim/new_affiliates.do |
| `wf_ratio_*` | global | load/labour_market.do | sim/new_affiliates.do |
| `wf_target_*` | global | load/labour_market.do | sim/new_affiliates.do |

## Loop variables, arguments and temporary objects seen in more than one module

- `yr`: ['loop'], local, read without a prior assignment in ['blocks/funded_dc.do', 'blocks/indexation_in_payment.do', 'blocks/option_right.do', 'blocks/survivors_of_active_members.do', 'blocks/threshold_indexation.do', 'blocks/top_up_and_lump_sum.do', 'blocks/year_params_db.do', 'blocks/year_params_dc.do', 'pens/append_new_pensions.do', 'pens/mortality_and_survivors.do', 'pens/update_stock.do', 'pens/year_params.do', 'report/affiliate_inyear.do', 'report/pensioner_inyear.do', 'setup/baseyear_affiliates.do', 'sim/age_and_eligibility_gaps.do', 'sim/annual_reference_values.do', 'sim/labour_market_and_wages.do', 'sim/new_affiliates.do', 'sim/retirees_to_pensioners.do', 'sim/retirement.do', 'sim/roll_forward.do']

## Special expansions and broad dynamic names (checked by hand)

- load/rules_dc.do:45: `di "Variable `v' for year `dc_yr': ``v'_`dc_yr''"`
- load/rules_dc.do:68: `di "Variable `v' for year `dc_yr': ``v'_`dc_yr''"`
- load/rules_dc.do:89: `di "Variable `v' for year `dc_yr': ``v'_`dc_yr''"`
- load/rules_dc.do:337: `di "Variable `v' for year `dc_yr': ``v'_`dc_yr''"`
- load/rules_db.do:88: `di "Variable `v' for year `db_yr': ``v'_`db_yr''"`
- load/rules_db.do:174: `di "Variable `v' for year `db_yr': ``v'_`db_yr''"`
- load/rules_db.do:195: `di "Variable `v' for year `db_yr': ``v'_`db_yr''"`
- load/rules_db.do:217: `di "Variable `v' for year `db_yr': ``v'_`db_yr''"`

## Names per module

### run_model.do
- global (12): db_thr_scale dc_thr_scale_ee dc_thr_scale_er dc_thr_scale_gov endyear last_pensioner_row last_row lastyear outdir paramdir seed startyear
- local (5): E max_processors root scenario yr

### load/load_scenario.do
- global (6): baseyear endyear horizon indir paramdir startyear
- local (6): _d _i _k _nset _t _v

### constants.do
- global (12): age_group_width anchor_log_range anchor_max_iter anchor_tol annuity_min_spread days_per_month density_log_floor hist_max_obs max_retries new_aff_min_months prob_ceiling prob_floor
- local (0): 

### load/presample_check.do
- global (5): baseyear_data baseyear_database indir presampled samplesize
- local (0): 

### load/population.do
- global (11): endyear pop_growth_rates popdir population_data population_database population_db_gender population_db_total population_extended population_max_year working_age_max working_age_min
- local (1): population_prior_year

### load/new_affiliate_pool.do
- global (9): affdir affiliates_compact affiliation_data affiliation_rate baseyear endyear population_database population_max_year samplesize
- local (3): u_start yr yr_cap

### load/wage_growth.do
- global (6): endyear startyear wage_grow_data wage_growth_database wage_growth_max_year wagegrowdir
- local (3): _c _cpi_last _y

### load/pensioners.do
- global (3): indir pensioners_data pensioners_database
- local (0): 

### load/mortality_life_expectancy.do
- global (8): life_expect_data life_expect_database lifedir lifeexpect_max_year mortality_data mortality_database mortality_max_year mortdir
- local (0): 

### load/labour_market.do
- global (11): baseyear emp_rate_target_last endyear indir labor_market_assumptions_data labor_market_mode lm_assumptions startyear turnover_last wf_growth_last workforce_data
- local (2): v yr

### load/models_and_tables.do
- global (20): indir jc_from_year jc_pvars jc_shares job_cat_data job_cat_mode job_entry_model job_exit_model labor_market_mode n_job_cat paramdir retire_rates_db retirement_model retirement_rates_data retirement_rule rr_by_retage rr_max_key rr_max_year rr_min_year transdir
- local (1): k

### load/lifecycle_model.do
- global (2): lifecycle_model lifecycledir
- local (0): 

### load/indexation_series.do
- global (4): indexation_database indexation_max_year wage_grow_data wagegrowdir
- local (0): 

### load/reporting_setup.do
- global (8): breakdown_files_list inyear_affiliate_reporting inyear_affiliate_reporting_tot inyear_pension_reporting inyear_pension_reporting_tot pension_breakdown_files_list pension_total_files_list total_files_list
- local (0): 

### load/rules_dc.do
- global (26): days_per_month dc_contributions_db dc_contributions_max_year dc_employee_db dc_employee_max_year dc_employee_yrs dc_employer_db dc_employer_max_year dc_employer_yrs dc_gov_max_year dc_gov_yrs dc_government_db dc_maxpen_max_year dc_minpen_max_year dc_minpen_yrs dc_performance_db dc_performance_max_year dc_performance_yrs dc_policy_max_year dc_policy_yrs dc_selfemp_db dc_selfemp_max_year dc_selfemp_yrs dc_wageunits_db indir paramdir
- local (4): b dc_yr dc_yrs v

### load/rules_db.do
- global (30): days_per_month db_accrual_max_year db_index_max_year db_index_yrs db_maxpen_max_year db_maxpen_yrs db_minpen_max_year db_minpen_yrs db_policy_max_year db_policy_yrs db_ref_wage_n db_surv_claim_rate db_surv_claim_rate_user db_surv_max_year db_surv_multi_share db_surv_multi_share_user db_survivor_data db_survivor_mode db_wageunits_db fin_aff fin_aff_file fin_grant fin_grant_file fin_pen fin_pen_file indir paramdir surv_sheet_vars survdir too_old_to_retire
- local (5): b db_yr s_yr surv_yrs v

### setup/baseyear_affiliates.do
- global (30): age_group_width baseyear baseyear_database db_ref_wage_max_n db_ref_wage_n db_ref_wage_type density_log_floor ent_grp_max ent_grp_min entrant_stats entrant_wage_data extended_output extended_output_data hist_max_obs histograms job_cat_mode labor_market_assumptions_data lifecycledir max_reliable_age presampled sample_merge samplesize stats_a stats_da stats_dga turnover_target wage_adjustment wage_stats wage_stats_max_age_grp wstats_index
- local (11): affiliates d emp exiters i new_affiliates prev reentrants samp w yr

### blocks/year_params_dc.do
- global (40): dc_contributions_max_year dc_covered_wage_max dc_covered_wage_min dc_maxpen_age_scale dc_maxpen_age_threshold dc_maxpen_max_year dc_maxpen_yos_scale dc_maxpen_yos_threshold dc_min_service_req dc_minpen_adj1 dc_minpen_adj2 dc_minpen_age dc_minpen_age_lvl dc_minpen_age_max dc_minpen_age_pct dc_minpen_age_step dc_minpen_base dc_minpen_max_year dc_minpen_refwage dc_minpen_wage dc_minpen_wage_lvl dc_minpen_wage_max dc_minpen_wage_pct dc_minpen_wage_step dc_minpen_yos dc_minpen_yos_lvl dc_minpen_yos_max dc_minpen_yos_pct dc_minpen_yos_step dc_pension_max dc_policy_max_year dc_retage_early_female dc_retage_early_male dc_retage_female dc_retage_male dc_ssc_ee dc_ssc_er dc_ssc_gov dc_ssc_se startyear
- local (5): yr yr_dc yr_dc_maxpen yr_dc_minpen yr_dc_policy

### blocks/year_params_db.do
- global (62): db_accrual_max_year db_accrual_rate_post db_accrual_reform_year db_alpha1 db_alpha2 db_alpha3 db_contrib_stop_service db_contribution_rate_ee db_contribution_rate_er db_covered_wage_max db_covered_wage_min db_discount_rate db_early_service_years db_index_max_year db_lumpsum_flag db_lumpsum_interest db_maxpen_age_scale db_maxpen_age_threshold db_maxpen_max_year db_maxpen_yos_scale db_maxpen_yos_threshold db_minpen_adj1 db_minpen_adj2 db_minpen_age db_minpen_age_lvl db_minpen_age_max db_minpen_age_pct db_minpen_age_step db_minpen_base db_minpen_index_wage db_minpen_max_year db_minpen_refwage db_minpen_wage db_minpen_wage_lvl db_minpen_wage_max db_minpen_wage_pct db_minpen_wage_step db_minpen_yos db_minpen_yos_lvl db_minpen_yos_max db_minpen_yos_pct db_minpen_yos_step db_mpi_anchor_coeff db_mpi_inflation_coeff db_mpi_realwage_coeff db_pay_periods db_pension_max db_policy_max_year db_ref_wage_n_cur db_retage_early_female db_retage_early_male db_retage_female db_retage_male db_revalor_anchor_coeff db_revalor_inflation_coeff db_revalor_realwage_coeff db_surv_max_year db_survivor_mode db_thr_scale startyear surv_sheet_vars too_old_to_retire
- local (10): b nb_er v yr yr_db_index yr_db_maxpen yr_db_minpen yr_db_policy yr_pol ys

### sim/new_affiliates.do
- global (12): age_group_width dc_year_start first_new hires_yr labor_market_mode last_new last_row lastyear samplesize startyear wf_after_hires_last wf_level
- local (9): d max_id n_need w w_new wf_exits wf_hires wf_stock yr
- global only because a value may be carried over: wf_after_hires_last wf_level

### sim/roll_forward.do
- global (7): emp_rate_target first_new last_new lastyear old_wage startyear turnover_target
- local (1): yr

### sim/age_and_eligibility_gaps.do
- global (14): db_early_service_years db_retage_early_female db_retage_early_male db_retage_female db_retage_male dc_min_service_req dc_retage_early_female dc_retage_early_male dc_retage_female dc_retage_male life_expect_database lifeexpect_max_year max_eligibility_age pension_pull
- local (1): yr

### sim/mortality.do
- global (2): mortality_database mortality_max_year
- local (0): 

### sim/labour_market_and_wages.do
- global (27): affiliates_now anchor_log_range anchor_max_iter anchor_tol db_accrual_reform_year dc_min_service_req density_log_floor emp_rate_target ent_grp_max ent_grp_min entrant_stats entrant_wage_data labor_market_mode max_reliable_age max_retries new_aff_min_months old_wage prob_ceiling prob_floor target_emp_rate wage_adjustment wage_growth_database wage_growth_max_year wage_growth_user wage_stats wage_stats_max_age_grp wstats_index
- local (10): achieved_avg_share attempt current_emp_rate m new_wage state_start v wage_growth_obs wage_ref_update yr

### blocks/survivors_of_active_members.do
- global (18): db_surv_child_end_age db_surv_child_student_age db_surv_children db_surv_claim_rate db_surv_family_cap db_surv_grant_flag db_surv_grant_months db_surv_multi_n db_surv_multi_share db_surv_pct_child db_surv_pct_multi db_surv_pct_single db_surv_spouse_gap db_surv_spouse_min_age db_surv_spouse_temp_years db_surv_student_share db_survivor_mode fin_grant
- local (1): yr

### blocks/disability.do
- global (0): 
- local (0): 

### sim/annual_reference_values.do
- global (20): db_covered_wage_max db_covered_wage_min db_ref_wage_m db_ref_wage_max_n db_ref_wage_n db_ref_wage_type db_revalor_anchor_coeff db_revalor_inflation_coeff db_revalor_realwage_coeff db_revalorization_rate dc_covered_wage_max dc_covered_wage_min density_log_floor indexation_database indexation_max_year pindex_anchor pindex_inflation pindex_realwage wage_growth_user wstats_index
- local (9): affiliates emp exiters i new_affiliates reentrants refwage_min samp yr

### blocks/funded_dc.do
- global (58): annuity_min_spread db_alpha1 db_alpha2 db_alpha3 dc_af_spread dc_annuity_indexed dc_annuity_rate dc_covered_wage_max dc_covered_wage_min dc_early_minpen_mult dc_employee_max_year dc_employer_max_year dc_fees_flat dc_fees_mer dc_gov_max_year dc_maxpen_age_scale dc_maxpen_age_threshold dc_maxpen_yos_scale dc_maxpen_yos_threshold dc_min_service_req dc_minpen_age dc_minpen_age_lvl dc_minpen_age_max dc_minpen_age_pct dc_minpen_age_step dc_minpen_base dc_minpen_wage dc_minpen_wage_lvl dc_minpen_wage_max dc_minpen_wage_pct dc_minpen_wage_step dc_minpen_yos dc_minpen_yos_lvl dc_minpen_yos_max dc_minpen_yos_pct dc_minpen_yos_step dc_net_return dc_nominal_rate dc_pension_growth dc_pension_max dc_performance_max_year dc_retage_early_female dc_retage_early_male dc_retage_female dc_retage_male dc_return_gross dc_return_is_real dc_ssc_ee dc_ssc_er dc_ssc_gov dc_thr_scale_ee dc_thr_scale_er dc_thr_scale_gov index_thresholds pindex_anchor pindex_inflation pindex_realwage wage_growth_user
- local (12): b minpen_age_dc minpen_wage_dc minpen_yos_dc nb_ee nb_er nb_gov yr yr_ee yr_er yr_gov yr_perf

### blocks/reference_wage.do
- global (4): db_ref_wage_max_n db_ref_wage_n db_ref_wage_n_cur db_ref_wage_type
- local (2): i n_ref

### blocks/eligibility_db.do
- global (5): db_early_service_years db_retage_early_female db_retage_early_male db_retage_female db_retage_male
- local (0): 

### blocks/accrual.do
- global (4): db_accrual_rate_post db_accrual_reform_year db_retage_female db_retage_male
- local (0): 

### blocks/minimum_pension_db.do
- global (16): db_minpen_age db_minpen_age_lvl db_minpen_age_max db_minpen_age_pct db_minpen_age_step db_minpen_base db_minpen_wage db_minpen_wage_lvl db_minpen_wage_max db_minpen_wage_pct db_minpen_wage_step db_minpen_yos db_minpen_yos_lvl db_minpen_yos_max db_minpen_yos_pct db_minpen_yos_step
- local (3): minpen_age_db minpen_wage_db minpen_yos_db

### blocks/maximum_pension_db.do
- global (5): db_maxpen_age_scale db_maxpen_age_threshold db_maxpen_yos_scale db_maxpen_yos_threshold db_pension_max
- local (0): 

### blocks/benefit_db.do
- global (0): 
- local (0): 

### blocks/expected_benefit_next_year.do
- global (7): db_accrual_rate_post db_accrual_reform_year db_early_service_years db_retage_early_female db_retage_early_male db_retage_female db_retage_male
- local (0): 

### blocks/threshold_indexation.do
- global (33): db_accrual_max_year db_covered_wage_max db_covered_wage_min db_minpen_adj1 db_minpen_adj2 db_minpen_base db_minpen_index_wage db_minpen_refwage db_minpen_wage db_minpen_wage_max db_mpi_anchor_coeff db_mpi_inflation_coeff db_mpi_realwage_coeff db_pension_max db_thr_scale dc_covered_wage_max dc_covered_wage_min dc_minpen_adj1 dc_minpen_adj2 dc_minpen_age_lvl dc_minpen_base dc_minpen_refwage dc_minpen_wage dc_minpen_wage_lvl dc_minpen_wage_max dc_minpen_yos_lvl dc_pension_max index_thresholds mpi_rate pindex_anchor pindex_inflation pindex_realwage wage_growth_user
- local (1): yr

### sim/retirement.do
- global (32): annuity_min_spread db_discount_rate db_early_service_years db_pay_periods db_retage_early_female db_retage_early_male db_retage_female db_retage_male dc_net_return dc_retage_early_female dc_retage_early_male dc_retage_female dc_retage_male jc_from_year jc_pvars jc_shares job_cat_mode mpi_rate n_job_cat prob_floor retire_no_hope retire_rates_db retirement_anchor retirement_rule retirement_share retmodel_max_age retmodel_min_age rr_by_retage rr_max_key rr_max_year rr_min_year too_old_to_retire
- local (13): anchor_elig cum_jc elig_anchor had_eligible jc_active k key_anchor pct_anchor prop_anchor r_db_adj u_jc xb_retire yr

### blocks/option_right.do
- global (1): dc_option_right
- local (4): opt_dc opt_n_ok opt_ok yr

### blocks/top_up_and_lump_sum.do
- global (3): db_contribution_rate_ee db_lumpsum_flag db_lumpsum_interest
- local (1): yr

### report/affiliate_inyear.do
- global (16): breakdown_files_list cube_combined db_contrib_stop_service db_pay_periods db_policy_max_year fin_aff fin_cwb fin_n fin_wb id_agg_yr population_db_total rpt_temp rpt_temp2 target_emp_rate total_files_list turnover_target
- local (29): _alive _cm _contrib _cwb _inactive _wb _yp meanvars r rollup_1 rollup_10 rollup_11 rollup_12 rollup_13 rollup_14 rollup_15 rollup_2 rollup_3 rollup_4 rollup_5 rollup_6 rollup_7 rollup_8 rollup_9 sumvars sumvars_plus_helpers sumvars_rollup var_order yr
- global only because a value may be carried over: fin_cwb fin_n fin_wb

### sim/retirees_to_pensioners.do
- global (4): chart_exit_files drop_zero_pensions extended_output output_charts
- local (1): yr

### report/affiliate_export.do
- global (12): breakdown_files_list endyear extended_output extended_output_data hist_max_obs histograms inyear_affiliate_reporting inyear_affiliate_reporting_tot outdir simname startyear total_files_list
- local (3): f histogram_outdir yr

### setup/baseyear_pensioners.do
- global (5): db_survivor_mode pensioners_database presampled samplesize startyear
- local (0): 

### pens/year_params.do
- global (9): db_alpha1 db_alpha2 db_alpha3 db_index_max_year db_pay_periods db_policy_max_year db_surv_max_year db_survivor_mode surv_sheet_vars
- local (5): v yr yr_db_index yr_pp ys

### pens/append_new_pensions.do
- global (3): age_group_width last_pensioner_row surv_pen_pending
- local (2): max_pensioner_id yr

### pens/mortality_and_survivors.do
- global (21): db_surv_child_end_age db_surv_child_student_age db_surv_children db_surv_claim_rate db_surv_family_cap db_surv_grant_flag db_surv_grant_months db_surv_multi_n db_surv_multi_share db_surv_pct_child db_surv_pct_multi db_surv_pct_single db_surv_spouse_gap db_surv_spouse_min_age db_surv_spouse_temp_years db_surv_student_share db_survivor_mode fin_grant mortality_database mortality_max_year surv_pen_pending
- local (3): has_surv_pen randnum_mortality yr

### blocks/indexation_in_payment.do
- global (10): db_alpha1 db_alpha2 db_alpha3 dc_annuity_indexed index_in_start_year indexation_database indexation_max_year pindex_anchor pindex_inflation pindex_realwage
- local (1): yr

### report/pensioner_inyear.do
- global (19): breakdown_files chart_newret_files chart_stock_files cubeA_combined db_pay_periods fin_pen fp_n1 fp_n3 fp_no fp_s1 fp_s3 fp_so output_charts pension_breakdown_files_list pension_total_files_list rpt_temp rpt_temp2 startyear sumvars_plus_sums
- local (40): _alive _sp jc_chartvars meanvar_names meanvar_sources r rollupA_1 rollupA_10 rollupA_11 rollupA_12 rollupA_13 rollupA_14 rollupA_15 rollupA_2 rollupA_3 rollupA_4 rollupA_5 rollupA_6 rollupA_7 rollupA_8 rollupA_9 rollupB_1 rollupB_10 rollupB_11 rollupB_12 rollupB_13 rollupB_14 rollupB_15 rollupB_16 rollupB_2 rollupB_3 rollupB_4 rollupB_5 rollupB_6 rollupB_7 rollupB_8 rollupB_9 rptp_vars sumvars yr
- global only because a value may be carried over: breakdown_files fp_n1 fp_n3 fp_no fp_s1 fp_s3 fp_so sumvars_plus_sums

### pens/update_stock.do
- global (1): age_group_width
- local (3): _end_age _end_yr yr

### report/financing.do
- global (13): db_policy_max_year fin_aff fin_aff_file fin_grant fin_grant_file fin_grant_sum fin_pen fin_pen_file fin_tmp gdp_fin_data indir outdir simname
- local (4): fin_yrs v y yp

### report/exports.do
- global (10): endyear inyear_affiliate_reporting inyear_affiliate_reporting_tot inyear_pension_reporting inyear_pension_reporting_tot outdir pension_breakdown_files_list pension_total_files_list simname startyear
- local (1): f

### report/charts.do
- global (23): baseyear chart_currency chart_exit_files chart_gdp_real_growth chart_label_db chart_label_dc chart_newret_files chart_script chart_stock_files chart_years charts_dir db_policy_max_year endyear gdp_data indir outdir output_charts popdir population_data simname startyear wage_grow_data wagegrowdir
- local (7): _y chart_pp chart_retages chartdir f y yp

### report/timing.do
- global (4): horizon outdir samplesize simname
- local (6): i nrows sec_label sec_time t timing_logpath


## Flags raised while converting

- none
