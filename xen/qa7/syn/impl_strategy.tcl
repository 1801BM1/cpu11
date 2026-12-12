# Same implementation strategy as the original Vivado projects
# (xen/qa7/qa7-<cpu>.tcl, run impl_3), needed to close the timing of some CPUs.
set_property strategy Performance_ExplorePostRoutePhysOpt [get_runs impl_1]
