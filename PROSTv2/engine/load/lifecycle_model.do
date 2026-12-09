*===================================================================================================
* PROSTv2 engine module: load/lifecycle_model.do
* Purpose : Life-cycle wage model.
* Inputs  : lifecycle_model
* Outputs : stored estimates lifecycle_stored
* Origin  : legacy engine lines 846-853, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_lifecycle_model. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_lifecycle_model
program define prost_lifecycle_model
//	STEP 1.8
//	Load the lifecycle wage growth rates into memory
	// wage_growth_method 2: steps by lifetime decile (blocks/wage_steps.do) instead of the regression
	if "${wage_growth_method}" == "2" {
		prost_load_wage_steps
		exit
	}
	cd "${lifecycledir}"
	estimates use "${lifecycle_model}"
	estimates store lifecycle_stored
end
