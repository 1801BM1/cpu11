// Include directory marker for FuseSoC (see ../../wbc_lib.core).
//
// The wbc_<cpu>.v wrappers have `include "../../lib/config.v", which is
// resolved relative to a board directory (xen/<board>/rtl). This directory
// is exactly two levels below xen/, so adding it to the include path makes
// the same path resolve to xen/lib/config.v with no change to the wrappers.
