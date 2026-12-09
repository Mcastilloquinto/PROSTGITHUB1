* Block: survivors   program: prost_survivors
* A death gives, with probability claim (applied as weight): a single spouse (share 1 - multi of the claims)
* or a family (share multi). Shares of the deceased's pension are capped at the family cap.
	set seed 1

* ---- Flat family rule (Mozambique): single survivor 50%, family 70%, cap 100%, one record a family
* Deceased: man, 70, weight 10, pension 1000. Claim rate 0.8, families 25% of the claims.
*   single spouse : weight 10 x 0.8 x 0.75 = 6 ; pension 0.5 x 1000 = 500
*   family        : weight 10 x 0.8 x 0.25 = 2 ; pension 0.7 x 1000 = 700
*   spouse: woman, 5 years younger, one year older by the time the pension starts (ageshift 1): 70 - 5 + 1 = 66
	ut_people 1 gender age weight base_pension
	replace gender = 1
	replace age = 70
	replace weight = 10
	replace base_pension = 1000
	prost_survivors, year(2031) start(2031) claim(0.8) multi(0.25) nrec(1) pct1(0.5) pctm(0.7) pctchild(-1) nchild(2) ///
		cap(1) gap(5) childend(18) studend(18) studshare(0) minage(0) tempyears(0) ageshift(1)
	ut_check "two records"                    _N 2
	ut_check "single spouse: weight 6"        weight[1] 6
	ut_check "single spouse: pension 500"     pension_benefit[1] 500
	ut_check "family: weight 2"               weight[2] 2
	ut_check "family: pension 700"            pension_benefit[2] 700
	ut_check "spouse is a woman"              gender[1] 2
	ut_check "spouse age 66"                  age[1] 66
	ut_check "survivor pension type 3"        pension_type[1] 3
	ut_check "status widowed (4)"             status[1] 4
	ut_check "starts in 2031"                 startyear[1] 2031
	ut_check "life pension: no end year"      surv_end_year[1] .

* ---- Per-child rule with a cap: spouse 50%, each of 2 children 10%, cap 60%, three records a family
*   full family share 0.5 + 2 x 0.1 = 0.7 -> capped at 0.6
*   spouse   : 0.5 x 0.6 / 0.7 = 0.428571 -> 428.571
*   each child: (0.6 - 0.428571) / 2 = 0.085714 -> 85.714 ; paid until age 18
*   single spouse (no children): min(0.5, 0.6) = 0.5 -> 500
	ut_people 1 gender age weight base_pension
	replace gender = 1
	replace age = 70
	replace weight = 10
	replace base_pension = 1000
	prost_survivors, year(2030) start(2030) claim(0.8) multi(0.25) nrec(3) pct1(0.5) pctm(0.7) pctchild(0.1) nchild(2) ///
		cap(0.6) gap(5) childend(18) studend(18) studshare(0) minage(0) tempyears(0) ageshift(0)
	ut_check "four records"                   _N 4
	ut_check "single spouse 500"              pension_benefit[1] 500
	ut_check "family spouse 428.571"          pension_benefit[2] 1000*0.5*0.6/0.7
	ut_check "child 85.714"                   pension_benefit[3] 1000*(0.6-0.5*0.6/0.7)/2
	ut_check "child pension ends at 18"       surv_end_age[3] 18
	ut_check "family total = cap x pension"   pension_benefit[2]+pension_benefit[3]+pension_benefit[4] 600
	ut_check "weights of the family records"  weight[4] 2

* ---- Mexican rules: widow 90%, each child 20% (30% without a parent), parents 20% only if alone, cap 100%
* Deceased: man, 40, weight 100, pension 1000. Claims 0.6 of deaths; of the claims 0.5 are a spouse with two
* children and 0.1 are two children alone (so 0.4 a spouse alone). Parents alone: 0.2 of deaths, one parent.
*   spouse alone   : weight 100 x 0.6 x 0.4 = 24 ; pension 0.9 x 1000 = 900
*   spouse + 2 children: weight 100 x 0.6 x 0.5 = 30 each record
*       full shares 0.9 + 2 x 0.2 = 1.3 > cap 1 -> all reduced by 1/1.3
*       spouse 0.9 / 1.3 = 0.692308 -> 692.308 ; each child (1 - 0.692308) / 2 = 0.153846 -> 153.846
*   2 children alone: weight 100 x 0.6 x 0.1 = 6 each ; 0.3 each (total 0.6 < cap) -> 300
*   parent alone   : weight 100 x 0.2 = 20 ; pension 0.2 x 1000 = 200 ; 25 years older than the deceased: 65 ; mother
	ut_people 1 gender age weight base_pension
	replace gender = 1
	replace age = 40
	replace weight = 100
	replace base_pension = 1000
	prost_survivors, year(2030) start(2030) claim(0.6) multi(0.5) nrec(3) pct1(0.9) pctm(.) pctchild(0.2) nchild(2) ///
		cap(1) gap(5) childend(16) studend(25) studshare(0) minage(0) tempyears(0) ageshift(0) ///
		orphan(0.1) pctorphan(0.3) parent(0.2) nparent(1) pctparent(0.2) pargap(25)
	ut_check "MEX: seven records"               _N 7
	ut_check "MEX: spouse alone, weight 24"     weight[1] 24
	ut_check "MEX: spouse alone, 900"           pension_benefit[1] 900
	ut_check "MEX: spouse in family, 692.308"   pension_benefit[2] 1000*0.9/1.3
	ut_check "MEX: child in family, 153.846"    pension_benefit[3] 1000*(1-0.9/1.3)/2
	ut_check "MEX: family adds to the cap"      pension_benefit[2]+pension_benefit[3]+pension_benefit[4] 1000
	ut_check "MEX: family weight 30"            weight[3] 30
	ut_check "MEX: orphan alone, 300"           pension_benefit[5] 300
	ut_check "MEX: orphan alone, weight 6"      weight[6] 6
	ut_check "MEX: orphan pension ends at 16"   surv_end_age[5] 16
	ut_check "MEX: parent, 200"                 pension_benefit[7] 200
	ut_check "MEX: parent, weight 20"           weight[7] 20
	ut_check "MEX: parent age 65"               age[7] 65
	ut_check "MEX: parent is the mother"        gender[7] 2
	ut_check "MEX: parent has a life pension"   surv_end_age[7] .
	* The spouse in the family is on 0.692 instead of 0.9: the full share comes back when the younger child reaches 16.
	* factor 0.9 / (0.9 / 1.3) = 1.3 ; year = 2030 + 16 - age of the younger child (ages are drawn, so read them)
	ut_check "MEX: spouse step-up factor 1.3"   surv_full_factor[2] 1.3
	ut_check "MEX: step-up when the younger child is 16" surv_full_year[2] 2030+16-min(age[3],age[4])
	ut_check "MEX: no step-up for the spouse alone"      surv_full_year[1] .
	ut_check "MEX: no step-up on a child record"         surv_full_factor[3] .
	* expected pensions per death: (24 x 900 + 30 x (692.308 + 2 x 153.846) + 2 x 6 x 300 + 20 x 200) / 100 = 592
	generate double _wp = weight * pension_benefit
	quietly summarize _wp
	ut_check "MEX: expected pension per death 592" r(sum)/100 592

* ---- Three orphans alone at 40% each: 1.2 > cap 1 -> each 1/3 of the pension = 333.333 ; no spouse, no parents
	ut_people 1 gender age weight base_pension
	replace gender = 2
	replace age = 35
	replace weight = 10
	replace base_pension = 1000
	prost_survivors, year(2030) start(2030) claim(1) multi(0) nrec(3) pct1(0.9) pctm(.) pctchild(0.2) nchild(3) ///
		cap(1) gap(5) childend(16) studend(25) studshare(0) minage(0) tempyears(0) ageshift(0) ///
		orphan(1) pctorphan(0.4)
	ut_check "orphans over the cap: three records"   _N 3
	ut_check "orphans over the cap: 333.333 each"    pension_benefit[1] 1000/3
	ut_check "orphans over the cap: weight 10"       weight[2] 10

* ---- Students: a quarter of the children are paid to 25 instead of 16 (as weights)
*   one deceased, weight 8, claim 1, all families (multi 1), two children: each child record splits into
*   weight 8 x 0.75 = 6 ending at 16 and weight 8 x 0.25 = 2 ending at 25
	ut_people 1 gender age weight base_pension
	replace gender = 1
	replace age = 40
	replace weight = 8
	replace base_pension = 1000
	prost_survivors, year(2030) start(2030) claim(1) multi(1) nrec(3) pct1(0.9) pctm(.) pctchild(0.2) nchild(2) ///
		cap(1) gap(5) childend(16) studend(25) studshare(0.25) minage(0) tempyears(0) ageshift(0)
	quietly summarize weight if surv_end_age == 16
	ut_check "students: weight ending at 16 = 12"    r(sum) 12
	quietly summarize weight if surv_end_age == 25
	ut_check "students: weight ending at 25 = 4"     r(sum) 4
	quietly count if missing(surv_end_age)
	ut_check "students: one spouse record"           r(N) 1

* ---- Temporary pension for a young spouse: life pension only from age 45, otherwise 5 years
*   Deceased man of 40 -> spouse 35 < 45 -> pension from 2030 ends in 2030 + 5 = 2035
	ut_people 1 gender age weight base_pension
	replace gender = 1
	replace age = 40
	replace weight = 10
	replace base_pension = 1000
	prost_survivors, year(2030) start(2030) claim(1) multi(0) nrec(1) pct1(0.5) pctm(0.7) pctchild(-1) nchild(2) ///
		cap(1) gap(5) childend(18) studend(18) studshare(0) minage(45) tempyears(5) ageshift(0)
	ut_check "one record (no families)"       _N 1
	ut_check "spouse age 35"                  age[1] 35
	ut_check "temporary pension ends 2035"    surv_end_year[1] 2035
	ut_check "weight 10"                      weight[1] 10
