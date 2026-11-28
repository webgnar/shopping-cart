class_name MixModulus
extends RefCounted
## The asphalt mix's modulus (T4, shared with T3 through the ageing shift; docs/ASPHALT_SCIENCE.md, Model 3, and the
## roadmap's shared quantities: one owner). The unaged mix: Mn/DOT 97-06 (Stroup-Gardiner & Newcomb 1997) Table 5.1,
## the MnROAD AC-20 50-blow Marshall mix (cell 18's mix design), resilient modulus (ASTM D4123) at -18, 1, 25 and
## 40 C under 0.1 s and 1.0 s load pulses, fitted to the MEPDG-type sigmoid in reduced time (NCHRP 973 eqs. 35-37
## form, time instead of frequency):
##   log E = DELTA + ALPHA / (1 + e^(BETA + GAMMA log tr)),  log tr = log t - log aT(T) - log aA,
##   log aT = A1 (T - T_REF) + A2 (T - T_REF)^2.
## The free fit degenerates (the data don't fix the curve's ends), so it is bounded: lower end 1 MPa or more, upper
## 25 GPa or less (an assumption; other bounds move the most-aged value by under 5 %). docs/asphalt_checks/loads_chain.py.
## Ageing: Model 2's AMAC step (NCHRP 973 eq. 51): the aged mix at reduced time t / (aT aA),
##   log aA = c (log |G*|aged - log |G*|0),  c = AMAC_C,
## with T2's binder stiffness (BinderAgeing.log_g). c = 0.54, T3's fit against MnROAD cell 19 cores at low
## temperature (Model 2, R1); NCHRP 973's universal value is 1.71. One value for both threads.

const DELTA := 6.0                       ## log Pa
const ALPHA := 4.375137815493316
const BETA := -0.9117207276778877
const GAMMA := 0.2924861795369904
const A1 := -0.12935081398024587         ## per C
const A2 := -2.184021887791129e-05       ## per C^2
const T_REF := 25.0                      ## C
const LOAD_TIME := 0.1                   ## s: the load pulse (97-06's 0.1 s test; about 15 mph, NCHRP 1-37A Table 3.3.1)
const AMAC_C := 0.54


## Pa: the mix's modulus at `temp_c`, aged by `log_aa` (ageing_shift), under a load pulse of `load_time` seconds.
static func modulus(temp_c: float, log_aa := 0.0, load_time := LOAD_TIME) -> float:
	var dt := temp_c - T_REF
	var log_tr := log(load_time) / log(10.0) - (A1 * dt + A2 * dt * dt) - log_aa
	return pow(10.0, DELTA + ALPHA / (1.0 + exp(BETA + GAMMA * log_tr)))


## log aA from the binder's ageing, Delta log |G*| = log |G*|aged - log |G*|0 (NCHRP 973 eq. 51).
static func ageing_shift(delta_log_g: float) -> float:
	return AMAC_C * delta_log_g
