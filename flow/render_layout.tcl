# Optional headless Magic GDS plot script (generates SVG layout image)
# Invoked by: make render (on a machine with Magic installed)
set pdk_dir     $::env(PDK_DIR)
set design_name $::env(DESIGN_NAME)
set gds_in      $::env(GDS_IN)
set out_svg     $::env(OUT_SVG)

gds readonly true
gds rescale false
gds read $gds_in
load $design_name
select top cell
box values 0 0 0 0
select top cell
plot svg $out_svg
puts "\[INFO\] Rendered layout SVG to $out_svg"
exit 0
