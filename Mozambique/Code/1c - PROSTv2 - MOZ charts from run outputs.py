"""Final charts for the Mozambique 100% baseline (MOZ_Baseline), drawn from the saved run outputs only.
Each chart: NN_name.png plus NN_name.xlsx with the data behind it, in Outputs/Charts/MOZ_Baseline."""
import os
import numpy as np
import pandas as pd
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.ticker import FuncFormatter

M = r'C:\Users\Duncan\OneDrive\World Bank\Mozambique'
O = os.path.join(M, 'Outputs')
SIM = 'MOZ_Baseline'
CD = os.path.join(O, 'Charts', SIM)
os.makedirs(CD, exist_ok=True)

def rgb(s):
    return tuple(int(v) / 255 for v in s.split())
NAVY, STEEL, LSTEEL = rgb('31 53 87'), rgb('108 141 176'), rgb('170 187 214')
MAROON, ROSE, GREY = rgb('123 58 75'), rgb('190 146 160'), rgb('156 160 168')

plt.rcParams.update({'font.family': 'Arial', 'font.size': 10, 'axes.edgecolor': '#999999',
                     'axes.spines.top': False, 'axes.spines.right': False, 'axes.grid': True,
                     'axes.grid.axis': 'y', 'grid.color': '#e6e6e6', 'grid.linewidth': 0.8,
                     'axes.titlesize': 12, 'axes.titleweight': 'bold', 'axes.titlecolor': NAVY,
                     'axes.titlelocation': 'left', 'legend.frameon': False, 'figure.dpi': 100})
SRC = 'Source: PROSTv2 Mozambique projection, MOZ_Baseline (100% sample), 2025-2080.'

def save(fig, name, data, note=None):
    fig.text(0.01, -0.01, SRC + ('\n' + note if note else ''), fontsize=7.5, color='#666666', va='top')
    fig.savefig(os.path.join(CD, name + '.png'), dpi=180, bbox_inches='tight')
    plt.close(fig)
    with pd.ExcelWriter(os.path.join(CD, name + '.xlsx')) as xw:
        if isinstance(data, dict):
            for k, v in data.items():
                v.to_excel(xw, sheet_name=k[:31], index=False)
        else:
            data.to_excel(xw, sheet_name='data', index=False)

thou = FuncFormatter(lambda v, p: f'{v:,.0f}')

# ---------------------------------------------------------------- data
fin = pd.read_csv(os.path.join(O, f'1_PROSTv2-{SIM}-Financing.csv'))
aff = pd.read_csv(os.path.join(O, f'1_PROSTv2-{SIM}-Inyear-Affiliate-Reporting-Totals.csv'), dtype=str)
aff = aff[(aff.age == 'Total') & (aff.gender == 'Total') & (aff.wage_decile == 'Total') & (aff.dens == 'Total')].copy()
for c in aff.columns:
    aff[c] = pd.to_numeric(aff[c], errors='coerce')
pbk = pd.read_csv(os.path.join(O, f'1_PROSTv2-{SIM}-Inyear-Pensioner-Reporting-Breakdowns.csv'), dtype=str)
# Macro assumptions (cpi): the copy saved by the run, else the input file macro_assumptions_MOZ.csv
_macro_run = os.path.join(O, f'1_PROSTv2-{SIM}-Macro-assumptions.csv')
wg = pd.read_csv(_macro_run if os.path.exists(_macro_run) else os.path.join(M, 'Inputs', 'macro_assumptions_MOZ.csv'))
pen = pd.read_stata(os.path.join(O, f'1_PROSTv2-{SIM}-Pensioners-2025-2080.dta'),
                    columns=['pension_type', 'startyear', 'age_retired', 'replacement_rate', 'weight', 'gender'],
                    convert_categoricals=False)

# Price index, 2025 = 1 (cpi of year t applies from t-1 to t; last year carried forward)
yrs = fin.year.values
cpi = wg.set_index('year').cpi.reindex(range(2025, yrs.max() + 1)).ffill() / 100
pidx = pd.Series(1.0, index=cpi.index)
for y in cpi.index[1:]:
    pidx[y] = pidx[y - 1] * (1 + cpi[y])
fin['pidx'] = fin.year.map(pidx)
fin = fin.merge(aff[['year', 'wage', 'num_affiliates', 'working_age_total']], on='year', how='left')
P = fin.pay_periods

# ---------------------------------------------------------------- 01 members
d = fin[['year', 'contributors', 'n_oldage', 'n_survivor']].copy()
d[['contributors', 'n_oldage', 'n_survivor']] /= 1000
fig, ax = plt.subplots(figsize=(8, 4.6))
ax.plot(d.year, d.contributors, color=NAVY, lw=2.2, label='Contributors')
ax.plot(d.year, d.n_oldage, color=MAROON, lw=2.2, label='Old-age pensioners')
ax.plot(d.year, d.n_survivor, color=ROSE, lw=2.2, label='Survivor pensions')
ax.set_title('Contributors and pensioners'); ax.set_ylabel('Thousands'); ax.yaxis.set_major_formatter(thou)
ax.set_ylim(0); ax.legend(loc='upper left')
save(fig, '01_members', d.rename(columns={'contributors': 'contributors_thousands', 'n_oldage': 'oldage_pensioners_thousands', 'n_survivor': 'survivor_pensions_thousands'}))

# ---------------------------------------------------------------- 02 dependency ratio
d = fin[['year']].copy()
d['oldage_per_100'] = 100 * fin.n_oldage / fin.contributors
d['all_per_100'] = 100 * (fin.n_oldage + fin.n_survivor) / fin.contributors
fig, ax = plt.subplots(figsize=(8, 4.6))
ax.plot(d.year, d.all_per_100, color=NAVY, lw=2.2, label='All pensions (old-age and survivor)')
ax.plot(d.year, d.oldage_per_100, color=STEEL, lw=2.2, ls='--', label='Old-age pensions')
ax.set_title('System dependency ratio'); ax.set_ylabel('Pensions per 100 contributors'); ax.set_ylim(0)
ax.legend(loc='upper left')
save(fig, '02_dependency_ratio', d)

# ---------------------------------------------------------------- 03 old-age pensioners by age and sex
b = pbk[(pbk.wage_decile_ret == 'Total') & (pbk.pension_class == 'Total') & (pbk.pension_type == 'Old-age')
        & (pbk.gender.isin(['Male', 'Female'])) & (pbk.age_grp != 'Total')].copy()
b['year'] = b.year.astype(int); b['age_grp'] = b.age_grp.astype(int); b['retired'] = b.retired.astype(float)
show = [2025, 2050, 2080]
b = b[b.year.isin(show) & (b.age_grp >= 40)]
b['age_grp'] = b.age_grp.clip(upper=95)
b = b.groupby(['year', 'gender', 'age_grp'], as_index=False).retired.sum()
ages = sorted(b.age_grp.unique())
fig, axs = plt.subplots(1, 3, figsize=(11, 4.4), sharey=True)
for ax, y in zip(axs, show):
    for i, (g, col) in enumerate([('Male', NAVY), ('Female', ROSE)]):
        v = b[(b.year == y) & (b.gender == g)].set_index('age_grp').retired.reindex(ages, fill_value=0) / 1000
        ax.bar(np.arange(len(ages)) + (i - 0.5) * 0.4, v.values, width=0.4, color=col, label='Men' if g == 'Male' else 'Women')
    ax.set_xticks(range(len(ages))); ax.set_xticklabels([f'{a}' if a < 95 else '95+' for a in ages], fontsize=8, rotation=90)
    ax.set_title(str(y), fontsize=11); ax.set_xlabel('Age group')
axs[0].set_ylabel('Thousands'); axs[0].legend(loc='upper left')
fig.suptitle('Old-age pensioners by age and sex', x=0.01, ha='left', fontweight='bold', color=NAVY, fontsize=12)
save(fig, '03_oldage_pensioners_age_sex', b.rename(columns={'retired': 'oldage_pensioners'}))

# ---------------------------------------------------------------- 04 new old-age retirees per year, by route
n = pen[(pen.pension_type == 1) & (pen.startyear >= 2025)].copy()
n['route'] = np.where(n.age_retired < 65, 'Before 65 (35 years of service)', 'At 65 or later')
d = n.pivot_table(index='startyear', columns='route', values='weight', aggfunc='sum', fill_value=0).reset_index()
d = d.rename(columns={'startyear': 'year'})
d['year'] = d.year.astype(int)
cols = ['Before 65 (35 years of service)', 'At 65 or later']
for c in cols:
    if c not in d: d[c] = 0
fig, ax = plt.subplots(figsize=(8, 4.6))
ax.bar(d.year, d[cols[0]] / 1000, color=NAVY, label=cols[0], width=0.8)
ax.bar(d.year, d[cols[1]] / 1000, bottom=d[cols[0]] / 1000, color=LSTEEL, label=cols[1], width=0.8)
ax.set_title('New old-age pensions per year'); ax.set_ylabel('Thousands'); ax.legend(loc='upper center', bbox_to_anchor=(0.32, 1.0))
save(fig, '04_new_retirees', d,
     note='2025 includes the backlog at the old retirement age of 60; the age rises to 65 in 2026. Age at retirement as recorded in the run.')

# ---------------------------------------------------------------- 05 age at retirement, by period
n['period'] = pd.cut(n.startyear, [2025, 2040, 2060, 2080], labels=['2026-2040', '2041-2060', '2061-2080'])
n['agec'] = n.age_retired.clip(50, 75).round().astype(int)
d = n.dropna(subset=['period']).pivot_table(index='agec', columns='period', values='weight', aggfunc='sum', fill_value=0, observed=False)
d = d.reindex(range(50, 76), fill_value=0)
d.index.name = 'agec'
d = 100 * d / d.sum()
fig, ax = plt.subplots(figsize=(8, 4.6))
for (c, col) in zip(d.columns, [LSTEEL, STEEL, NAVY]):
    ax.plot(d.index, d[c], color=col, lw=2.2, marker='o', ms=3, label=str(c))
ax.set_title('Age at retirement of new old-age pensioners'); ax.set_ylabel('Percent of new pensions in the period')
ax.set_xlabel('Age at retirement (50 or younger and 75 or older grouped)'); ax.set_ylim(0); ax.legend(title='Year of retirement')
save(fig, '05_age_at_retirement', d.reset_index().rename(columns={'agec': 'age_retired'}))

# ---------------------------------------------------------------- 06 average pension
d = fin[['year']].copy()
d['oldage_nominal'] = fin.spend_oldage / (P * fin.n_oldage)
d['survivor_nominal'] = fin.spend_survivor / (P * fin.n_survivor)
d['oldage_real_2025'] = d.oldage_nominal / fin.pidx
d['survivor_real_2025'] = d.survivor_nominal / fin.pidx
d['avg_contributor_wage_nominal'] = fin.wage
d['oldage_pct_avg_wage'] = 100 * d.oldage_nominal / fin.wage
d['survivor_pct_avg_wage'] = 100 * d.survivor_nominal / fin.wage
fig, axs = plt.subplots(1, 2, figsize=(11, 4.4))
ax = axs[0]
ax.plot(d.year, d.oldage_real_2025 / 1000, color=MAROON, lw=2.2, label='Old-age')
ax.plot(d.year, d.survivor_real_2025 / 1000, color=ROSE, lw=2.2, label='Survivor')
ax.set_title('Thousands of 2025 MZN per month', fontsize=10.5); ax.set_ylim(0); ax.legend(loc='upper left')
ax = axs[1]
ax.plot(d.year, d.oldage_pct_avg_wage, color=MAROON, lw=2.2, label='Old-age')
ax.plot(d.year, d.survivor_pct_avg_wage, color=ROSE, lw=2.2, label='Survivor')
ax.set_title('Percent of the average contributor wage', fontsize=10.5); ax.set_ylim(0)
fig.suptitle('Average pension in payment', x=0.01, ha='left', fontweight='bold', color=NAVY, fontsize=12)
save(fig, '06_average_pension', d, note='Spending / (13 payments x pensions in payment). Real values deflated by the CPI of the wage growth input file (2025 = 1).')

# ---------------------------------------------------------------- 07 replacement rate of new retirees
r = n.groupby('startyear').apply(lambda x: pd.Series({'replacement_rate': np.average(x.replacement_rate, weights=x.weight),
                                                      'share_100pct': 100 * x.weight[x.replacement_rate >= 99.99].sum() / x.weight.sum(),
                                                      'new_pensions': x.weight.sum()}), include_groups=False).reset_index()
r = r.rename(columns={'startyear': 'year'}); r['year'] = r.year.astype(int)
r = r[r.year >= 2026]
fig, ax = plt.subplots(figsize=(8, 4.6))
ax.plot(r.year, r.replacement_rate, color=NAVY, lw=2.2, label='Average replacement rate')
ax.plot(r.year, r.share_100pct, color=STEEL, lw=2.2, ls='--', label='Share at 100% (35+ years of service)')
ax.set_title('Replacement rate of new old-age pensions'); ax.set_ylabel('Percent of the last wage'); ax.set_ylim(0, 105)
ax.legend(loc='lower left')
save(fig, '07_replacement_rate', r, note='Pension at award / reference wage, weighted. 2025 (backlog at age 60) not shown.')

# ---------------------------------------------------------------- 08 spending, real
d = fin[['year']].copy()
for c in ['spend_oldage', 'spend_survivor', 'admin_costs', 'revenue']:
    d[c + '_bn_2025mzn'] = fin[c] / fin.pidx / 1e9
fig, ax = plt.subplots(figsize=(8, 4.6))
ax.stackplot(d.year, d.spend_oldage_bn_2025mzn, d.spend_survivor_bn_2025mzn, d.admin_costs_bn_2025mzn,
             colors=[MAROON, ROSE, GREY], labels=['Old-age pensions', 'Survivor pensions', 'Administration'])
ax.plot(d.year, d.revenue_bn_2025mzn, color=NAVY, lw=2.2, label='Contribution revenue')
ax.set_title('Spending and revenue in real terms'); ax.set_ylabel('Billions of 2025 MZN per year'); ax.yaxis.set_major_formatter(thou)
ax.legend(loc='upper left')
save(fig, '08_spending_real', d)

# ---------------------------------------------------------------- 09 revenue, spending and balance, % GDP
d = fin[['year', 'revenue_pct_gdp', 'spending_pct_gdp', 'admin_costs_pct_gdp', 'balance_pct_gdp']].copy()
d['total_cost_pct_gdp'] = d.spending_pct_gdp + d.admin_costs_pct_gdp
fig, ax = plt.subplots(figsize=(8, 4.6))
ax.bar(d.year, d.balance_pct_gdp, color=[ROSE if v < 0 else LSTEEL for v in d.balance_pct_gdp], width=0.8, label='Balance (deficit = Treasury transfer)')
ax.plot(d.year, d.revenue_pct_gdp, color=NAVY, lw=2.2, label='Contribution revenue')
ax.plot(d.year, d.total_cost_pct_gdp, color=MAROON, lw=2.2, label='Spending incl. administration')
ax.axhline(0, color='#888888', lw=0.8)
ax.set_title('Revenue, spending and balance'); ax.set_ylabel('Percent of GDP'); ax.legend(loc='upper left', fontsize=9)
for y in [2025, 2050, 2060, 2080]:
    v = d.loc[d.year == y, 'balance_pct_gdp'].iloc[0]
    ax.annotate(f'{v:.2f}', (y, v), xytext=(0, -11), textcoords='offset points', ha='center', fontsize=8, color=MAROON)
save(fig, '09_financing_pct_gdp', d)

# ---------------------------------------------------------------- 10 spending by component, % GDP
d = fin[['year', 'spend_oldage_pct_gdp', 'spend_survivor_pct_gdp', 'admin_costs_pct_gdp']].copy()
fig, ax = plt.subplots(figsize=(8, 4.6))
ax.stackplot(d.year, d.spend_oldage_pct_gdp, d.spend_survivor_pct_gdp, d.admin_costs_pct_gdp,
             colors=[MAROON, ROSE, GREY], labels=['Old-age pensions', 'Survivor pensions', 'Administration'])
ax.set_title('Spending by component'); ax.set_ylabel('Percent of GDP'); ax.legend(loc='upper left')
save(fig, '10_spending_components_pct_gdp', d)

# ---------------------------------------------------------------- 11 revenue drivers
d = fin[['year']].copy()
d['wage_bill_pct_gdp'] = 100 * fin.contrib_wage_bill / (fin.gdp_lcu_billions * 1e9)
d['revenue_pct_gdp'] = fin.revenue_pct_gdp
base = fin.iloc[0]
d['real_gdp_index'] = (fin.gdp_lcu_billions / fin.pidx) / (base.gdp_lcu_billions / base.pidx) * 100
d['real_wage_bill_index'] = (fin.contrib_wage_bill / fin.pidx) / (base.contrib_wage_bill / base.pidx) * 100
d['contributors_index'] = fin.contributors / base.contributors * 100
fig, axs = plt.subplots(1, 2, figsize=(11, 4.4))
ax = axs[0]
ax.plot(d.year, d.real_gdp_index, color=GREY, lw=2.2, label='Real GDP')
ax.plot(d.year, d.real_wage_bill_index, color=NAVY, lw=2.2, label='Real contributory wage bill')
ax.plot(d.year, d.contributors_index, color=STEEL, lw=2.2, ls='--', label='Contributors')
ax.set_yscale('log'); ax.set_title('Index, 2025 = 100 (log scale)', fontsize=10.5); ax.legend(loc='upper left')
ax.yaxis.set_major_formatter(thou)
ax = axs[1]
ax2 = ax.twinx(); ax2.spines['right'].set_visible(True); ax2.grid(False)
ax.plot(d.year, d.wage_bill_pct_gdp, color=NAVY, lw=2.2, label='Wage bill (left)')
ax2.plot(d.year, d.revenue_pct_gdp, color=MAROON, lw=2.2, label='Revenue (right)')
ax.set_ylim(0); ax2.set_ylim(0); ax.set_title('Percent of GDP', fontsize=10.5)
h1, l1 = ax.get_legend_handles_labels(); h2, l2 = ax2.get_legend_handles_labels(); ax.legend(h1 + h2, l1 + l2, loc='upper right')
fig.suptitle('Why revenue falls as a share of GDP', x=0.01, ha='left', fontweight='bold', color=NAVY, fontsize=12)
save(fig, '11_revenue_drivers', d, note='Real GDP grows 5% a year in the long run; real wages 2-2.5% and contributors about 0.9% a year (input assumptions).')

print('charts written to', CD)
print(sorted(os.listdir(CD)))
