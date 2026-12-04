import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Centralised editorial icon registry for Lumestead backed by MIT-licensed
/// `lucide_icons_flutter` (`1.5–2 px` geometric stroke icons).
class LumesteadIcons {
  const LumesteadIcons._();

  static void warmUpTreeShaking() => LucideIcons.forceCompileTimeTreeShaking();

  static const IconData library = LucideIcons.images;
  static const IconData libraryFilled = LucideIcons.images;
  static const IconData timeline = LucideIcons.calendar;
  static const IconData albums = LucideIcons.bookImage;
  static const IconData albumsFilled = LucideIcons.bookImage;
  static const IconData favorites = LucideIcons.heart;
  static const IconData favoritesFilled = LucideIcons.heart;
  static const IconData search = LucideIcons.search;
  static const IconData settings = LucideIcons.slidersHorizontal;
  static const IconData settingsFilled = LucideIcons.slidersHorizontal;
  static const IconData palette = LucideIcons.palette;
  static const IconData upload = LucideIcons.cloudUpload;
  static const IconData folder = LucideIcons.folder;
  static const IconData smartAlbum = LucideIcons.wandSparkles;
  static const IconData repo = LucideIcons.folderGit2;
  static const IconData lock = LucideIcons.lock;
  static const IconData publicGlobe = LucideIcons.globe;
  static const IconData info = LucideIcons.info;
  static const IconData close = LucideIcons.x;
  static const IconData back = LucideIcons.arrowLeft;
  static const IconData forward = LucideIcons.arrowRight;
  static const IconData chevronDown = LucideIcons.chevronDown;
  static const IconData chevronLeft = LucideIcons.chevronLeft;
  static const IconData chevronRight = LucideIcons.chevronRight;
  static const IconData check = LucideIcons.check;
  static const IconData checkCircle = LucideIcons.checkCircle2;
  static const IconData add = LucideIcons.plus;
  static const IconData delete = LucideIcons.trash2;
  static const IconData edit = LucideIcons.pencil;
  static const IconData download = LucideIcons.download;
  static const IconData share = LucideIcons.share;
  static const IconData fullscreen = LucideIcons.maximize2;
  static const IconData fullscreenExit = LucideIcons.minimize2;
  static const IconData play = LucideIcons.play;
  static const IconData pause = LucideIcons.pause;
  static const IconData film = LucideIcons.film;
  static const IconData volume = LucideIcons.volume2;
  static const IconData volumeMuted = LucideIcons.volumeX;
  static const IconData gridUniform = LucideIcons.grid2x2;
  static const IconData gridMasonry = LucideIcons.layoutDashboard;
  static const IconData darkMode = LucideIcons.moon;
  static const IconData lightMode = LucideIcons.sun;
  static const IconData warning = LucideIcons.triangleAlert;
  static const IconData error = LucideIcons.circleAlert;
  static const IconData offline = LucideIcons.cloudOff;
  static const IconData refresh = LucideIcons.refreshCw;
  static const IconData zoomIn = LucideIcons.zoomIn;
  static const IconData zoomOut = LucideIcons.zoomOut;
  static const IconData camera = LucideIcons.camera;
  static const IconData more = LucideIcons.ellipsis;
  static const IconData selectAll = LucideIcons.squareCheck;
  static const IconData shield = LucideIcons.shieldCheck;
  static const IconData branch = LucideIcons.gitBranch;
  static const IconData eye = LucideIcons.eye;
  static const IconData eyeOff = LucideIcons.eyeOff;
}
