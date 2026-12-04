import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' as mui;

/// Centralised icon registry for Lumestead.
///
/// Isolates `package:material_ui` icon glyphs so feature screens and design
/// system components depend solely on `LumesteadIcons` and `package:flutter/widgets.dart`.
class LumesteadIcons {
  const LumesteadIcons._();

  static const IconData library = mui.Icons.photo_library_outlined;
  static const IconData libraryFilled = mui.Icons.photo_library;
  static const IconData timeline = mui.Icons.calendar_today_outlined;
  static const IconData albums = mui.Icons.collections_bookmark_outlined;
  static const IconData albumsFilled = mui.Icons.collections_bookmark;
  static const IconData favorites = mui.Icons.favorite_border_rounded;
  static const IconData favoritesFilled = mui.Icons.favorite_rounded;
  static const IconData search = mui.Icons.search_rounded;
  static const IconData settings = mui.Icons.settings_outlined;
  static const IconData settingsFilled = mui.Icons.settings;
  static const IconData palette = mui.Icons.palette_outlined;
  static const IconData upload = mui.Icons.cloud_upload_outlined;
  static const IconData folder = mui.Icons.folder_outlined;
  static const IconData smartAlbum = mui.Icons.auto_awesome_outlined;
  static const IconData repo = mui.Icons.dns_outlined;
  static const IconData lock = mui.Icons.lock_outline_rounded;
  static const IconData publicGlobe = mui.Icons.public_rounded;
  static const IconData info = mui.Icons.info_outline_rounded;
  static const IconData close = mui.Icons.close_rounded;
  static const IconData back = mui.Icons.arrow_back_rounded;
  static const IconData forward = mui.Icons.arrow_forward_rounded;
  static const IconData chevronDown = mui.Icons.keyboard_arrow_down_rounded;
  static const IconData chevronLeft = mui.Icons.chevron_left_rounded;
  static const IconData chevronRight = mui.Icons.chevron_right_rounded;
  static const IconData check = mui.Icons.check_rounded;
  static const IconData add = mui.Icons.add_rounded;
  static const IconData delete = mui.Icons.delete_outline_rounded;
  static const IconData edit = mui.Icons.edit_outlined;
  static const IconData download = mui.Icons.download_outlined;
  static const IconData share = mui.Icons.ios_share_rounded;
  static const IconData fullscreen = mui.Icons.fullscreen_rounded;
  static const IconData fullscreenExit = mui.Icons.fullscreen_exit_rounded;
  static const IconData play = mui.Icons.play_arrow_rounded;
  static const IconData pause = mui.Icons.pause_rounded;
  static const IconData gridUniform = mui.Icons.grid_view_rounded;
  static const IconData gridMasonry = mui.Icons.view_quilt_outlined;
  static const IconData darkMode = mui.Icons.dark_mode_outlined;
  static const IconData lightMode = mui.Icons.light_mode_outlined;
  static const IconData warning = mui.Icons.warning_amber_rounded;
  static const IconData error = mui.Icons.error_outline_rounded;
  static const IconData offline = mui.Icons.cloud_off_rounded;
  static const IconData refresh = mui.Icons.refresh_rounded;
  static const IconData zoomIn = mui.Icons.zoom_in_rounded;
  static const IconData zoomOut = mui.Icons.zoom_out_rounded;
  static const IconData camera = mui.Icons.camera_alt_outlined;
  static const IconData more = mui.Icons.more_horiz_rounded;
  static const IconData selectAll = mui.Icons.select_all_rounded;
  static const IconData shield = mui.Icons.verified_user_outlined;
  static const IconData branch = mui.Icons.call_split_rounded;
}
