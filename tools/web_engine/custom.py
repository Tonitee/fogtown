# Slim Godot web engine for Fogtown: the official web export template minus
# the engine parts the game never uses, so the browser downloads less.
# Built by .github/workflows/deploy-web.yml (cached per Godot version and
# this file) with:  scons platform=web target=template_release profile=<this file>
# Before turning a module back on, check the game really needs it at run time
# (most of these are only used by the editor while importing assets).

threads = "no"                # GitHub Pages can't send the headers threads need
production = "yes"            # full link-time optimisation
optimize = "size"             # same as the official web templates
deprecated = "yes"            # the game still uses Color8() and friends
disable_xr = "yes"
disable_physics_2d = "yes"    # 3D game; 3D physics is Jolt
disable_navigation_2d = "yes"

# 3D physics: Jolt only (project.godot picks Jolt)
module_godot_physics_3d_enabled = "no"
# text: simple text server is enough for our Latin-alphabet UI (drops HarfBuzz + ICU)
module_text_server_adv_enabled = "no"
module_text_server_fb_enabled = "yes"
module_msdfgen_enabled = "yes"   # UIKit draws its text with MSDF fonts
# import-time only (models, textures, LODs, collision)
module_gltf_enabled = "no"
module_fbx_enabled = "no"
module_meshoptimizer_enabled = "no"
module_xatlas_unwrap_enabled = "no"
module_vhacd_enabled = "no"
module_astcenc_enabled = "no"
module_basis_universal_enabled = "no"
module_bcdec_enabled = "no"
module_betsy_enabled = "no"
module_cvtt_enabled = "no"
module_etcpak_enabled = "no"
module_lightmapper_rd_enabled = "no"
# image and sound formats the game doesn't ship (textures are PNG/WebP, sounds Ogg)
module_bmp_enabled = "no"
module_dds_enabled = "no"
module_hdr_enabled = "no"
module_jpg_enabled = "no"
module_ktx_enabled = "no"
module_tga_enabled = "no"
module_tinyexr_enabled = "no"
module_minimp3_enabled = "no"
module_theora_enabled = "no"
module_interactive_music_enabled = "no"
# networking, VR, misc nodes we don't use
module_enet_enabled = "no"
module_multiplayer_enabled = "no"
module_webrtc_enabled = "no"
module_websocket_enabled = "no"
module_upnp_enabled = "no"
module_jsonrpc_enabled = "no"
module_mbedtls_enabled = "no"
module_openxr_enabled = "no"
module_webxr_enabled = "no"
module_mobile_vr_enabled = "no"
module_camera_enabled = "no"
module_csg_enabled = "no"
module_gridmap_enabled = "no"
module_noise_enabled = "no"
module_regex_enabled = "no"
module_zip_enabled = "no"
module_raycast_enabled = "no"
module_mono_enabled = "no"
