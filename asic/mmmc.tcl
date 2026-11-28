# EnviroSense - Innovus MMMC setup (gpdk090)
set LIBDIR /home/install/FOUNDRY/digital/90nm/dig/lib

create_library_set -name slow_ls -timing [list $LIBDIR/slow.lib]
create_library_set -name fast_ls -timing [list $LIBDIR/fast.lib]

create_rc_corner   -name rc_typ

create_delay_corner -name slow_dc -library_set slow_ls -rc_corner rc_typ
create_delay_corner -name fast_dc -library_set fast_ls -rc_corner rc_typ

create_constraint_mode -name func -sdc_files [list constraints.sdc]

create_analysis_view -name setup_view -constraint_mode func -delay_corner slow_dc
create_analysis_view -name hold_view  -constraint_mode func -delay_corner fast_dc

set_analysis_view -setup [list setup_view] -hold [list hold_view]
