# Restore the authored scene plates (E5 watercolor bitmaps) as the base layer
# under every ambient scene host. The procedural AmbientSceneArt stays only as
# the bundle-missing fallback, so a broken asset degrades instead of blanking.
$ErrorActionPreference = 'Stop'
Set-Location F:\Between-Us
$NL = "`r`n"
function Join-Lines([string[]]$lines) { return ($lines -join $NL) + $NL }

# ---------- 1. romantic_scene_background.dart ----------
$p = 'lib\shared\scenes\romantic_scene_background.dart'
$t = [System.IO.File]::ReadAllText($p)

if (-not $t.Contains("import 'scene_art_assets.dart';")) {
  $t = $t.Replace(
    "import 'scene_animated_painters.dart';" + $NL,
    "import 'scene_animated_painters.dart';" + $NL + "import 'scene_art_assets.dart';" + $NL
  )
}

$oldMethod = @'
  /// Ambient Background 3.0 static plate.
  ///
  /// Light and dark scenes are composed independently with procedural far /
  /// middle / near planes. No shared bitmap is dimmed with a black overlay;
  /// the original animated raster painters stay mounted above this art.
  Widget _rasterStaticLayer(bool isDark) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: AmbientSceneArt(kind: widget.kind, isDark: isDark),
        isComplex: true,
        willChange: false,
      ),
    );
  }
'@ -split "`n" | ForEach-Object { $_.TrimEnd("`r") }
$oldMethodText = (Join-Lines $oldMethod)

if (-not $t.Contains($oldMethodText)) { throw 'anchors: romantic plate method not found' }

$newMethod = @'
  /// Authored scene plate — the page's material identity.
  ///
  /// The watercolor plate (rose garden, moon lake, autumn maple, milky way) is
  /// what makes each tab feel like a place instead of a stack of cards; the
  /// ambient painters above it only add movement. Dark mode dims the same plate
  /// rather than re-drawing it, so both themes keep identical composition. The
  /// procedural art remains as the fallback when the bundle is missing.
  Widget _rasterStaticLayer(bool isDark) {
    final fallback = RepaintBoundary(
      child: CustomPaint(
        painter: AmbientSceneArt(kind: widget.kind, isDark: isDark),
        isComplex: true,
        willChange: false,
      ),
    );
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Image.asset(
              SceneArtAssets.pathFor(widget.kind),
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              filterQuality: FilterQuality.high,
              gaplessPlayback: true,
              errorBuilder: (context, error, stackTrace) => fallback,
            ),
          ),
          if (isDark)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: AppTheme.deepNight.withValues(alpha: 0.42),
                ),
              ),
            ),
        ],
      ),
    );
  }
'@ -split "`n" | ForEach-Object { $_.TrimEnd("`r") }

$t = $t.Replace($oldMethodText, (Join-Lines $newMethod))

if (-not $t.Contains("import '../../app/app_theme.dart';")) {
  $t = $t.Replace(
    "import '../../shared/design/shuo_motion.dart';" + $NL,
    "import '../../app/app_theme.dart';" + $NL + "import '../../shared/design/shuo_motion.dart';" + $NL
  )
}

[System.IO.File]::WriteAllText($p, $t)
Write-Output "patched $p"

# ---------- 2. dreamy_scene_backdrop.dart ----------
$p2 = 'lib\shared\widgets\dreamy_scene_backdrop.dart'
$d = [System.IO.File]::ReadAllText($p2)
$dIsCrlf = $d.Contains("`r`n")
$dnl = if ($dIsCrlf) { "`r`n" } else { "`n" }

if (-not $d.Contains("scene_art_assets.dart")) {
  $d = $d.Replace(
    "import '../scenes/scene_elapsed_animation.dart';",
    "import '../scenes/scene_art_assets.dart';" + $dnl + "import '../scenes/scene_elapsed_animation.dart';"
  )
}

$oldLayer = @'
        RepaintBoundary(
          child: CustomPaint(
            painter: AmbientSceneArt(kind: _artKind, isDark: isDark),
            isComplex: true,
            willChange: false,
          ),
        ),
'@ -split "`n" | ForEach-Object { $_.TrimEnd("`r") }
$oldLayerText = (($oldLayer -join $dnl) + $dnl)

if (-not $d.Contains($oldLayerText)) { throw 'anchors: dreamy plate layer not found' }

$newLayer = @'
        RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: Image.asset(
                  SceneArtAssets.pathFor(_artKind),
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  filterQuality: FilterQuality.high,
                  gaplessPlayback: true,
                  errorBuilder: (context, error, stackTrace) => CustomPaint(
                    painter: AmbientSceneArt(kind: _artKind, isDark: isDark),
                    isComplex: true,
                    willChange: false,
                  ),
                ),
              ),
              if (isDark)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: AppTheme.deepNight.withValues(alpha: 0.42),
                    ),
                  ),
                ),
            ],
          ),
        ),
'@ -split "`n" | ForEach-Object { $_.TrimEnd("`r") }

$d = $d.Replace($oldLayerText, (($newLayer -join $dnl) + $dnl))

if (-not $d.Contains("app_theme.dart")) {
  $d = $d.Replace(
    "import '../design/shuo_motion.dart';",
    "import '../../app/app_theme.dart';" + $dnl + "import '../design/shuo_motion.dart';"
  )
}

[System.IO.File]::WriteAllText($p2, $d)
Write-Output "patched $p2"
