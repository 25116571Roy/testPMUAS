import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../models/custom_sprite_pack.dart';
import '../providers/app_state_provider.dart';
import '../services/camera_sprite_service.dart';
import '../utils/device_permissions.dart';
import '../utils/sprite_file_store.dart';

/// Custom Sprites studio allowing camera/gallery sprite overrides with revert-to-original (MP-PM-10).
class CustomSpritesScreen extends StatefulWidget {
  const CustomSpritesScreen({
    super.key,
    this.cameraService,
    this.permissionHelper,
  });

  final CameraSpriteService? cameraService;
  final DevicePermissionHelper? permissionHelper;

  @override
  State<CustomSpritesScreen> createState() => _CustomSpritesScreenState();
}

class _CustomSpritesScreenState extends State<CustomSpritesScreen> {
  late final CameraSpriteService _cameraService;
  late final DevicePermissionHelper _permissionHelper;
  SpriteCategory _selectedCategory = SpriteCategory.actors;
  String? _busyAssetPath;

  @override
  void initState() {
    super.initState();
    _cameraService = widget.cameraService ?? CameraSpriteService();
    _permissionHelper = widget.permissionHelper ?? DevicePermissionHelper();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppStateProvider>();
    final pack = provider.customSprites;
    final slots = SpriteSlotCatalog.forCategory(_selectedCategory);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'CUSTOM SPRITES',
          style: TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
            letterSpacing: 1.4,
          ),
        ),
        actions: [
          if (pack.hasAnyCustom)
            IconButton(
              tooltip: 'Revert All to Original',
              icon: const Icon(Icons.restore, color: AppTheme.redAccent),
              onPressed: () => _confirmResetAll(provider),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildPackHeader(pack, provider),
            _buildCategoryBar(pack),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 760
                      ? 3
                      : (constraints.maxWidth >= 460 ? 2 : 1);
                  return GridView.builder(
                    padding: const EdgeInsets.all(12),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      mainAxisExtent: 126,
                    ),
                    itemCount: slots.length,
                    itemBuilder: (ctx, i) {
                      final slot = slots[i];
                      return _SpriteSlotCard(
                        slot: slot,
                        customFilePath: pack.customFileFor(slot.assetPath),
                        packEnabled: pack.enabled,
                        isBusy: _busyAssetPath == slot.assetPath,
                        onTapPreview: () => _openDetailPreview(
                          slot,
                          pack.customFileFor(slot.assetPath),
                        ),
                        onPick: () => _showSourceSheet(slot, provider),
                        onRevert: pack.customFileFor(slot.assetPath) != null
                            ? () => _revertSingleSlot(slot, provider)
                            : null,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPackHeader(CustomSpritePack pack, AppStateProvider provider) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.panelDark,
        border: Border.all(
          color: pack.enabled && pack.hasAnyCustom
              ? AppTheme.cyanAccent
              : AppTheme.panelBorder,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pack.hasAnyCustom
                          ? 'CUSTOM PACK (${pack.customCount}/${SpriteSlotCatalog.all.length} SET)'
                          : 'ORIGINAL SPRITE PACK',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: AppTheme.cyanAccent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Square-cropped to 128x128 • Circular mask + profile ring on balls',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: pack.enabled,
                activeThumbColor: AppTheme.greenAccent,
                onChanged: (v) => provider.toggleCustomSpritesEnabled(v),
              ),
            ],
          ),
          if (pack.hasAnyCustom) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    pack.enabled
                        ? 'Custom overrides active in Play & Level Maker'
                        : 'Temporarily using Original sprites (pack kept)',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      color: pack.enabled
                          ? AppTheme.greenAccent
                          : AppTheme.amberAccent,
                    ),
                  ),
                ),
                PixelButton(
                  label: 'REVERT ALL',
                  compact: true,
                  icon: Icons.restore,
                  accentColor: AppTheme.redAccent,
                  onPressed: () => _confirmResetAll(provider),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryBar(CustomSpritePack pack) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          for (final cat in SpriteCategory.values) ...[
            Expanded(
              child: InkWell(
                onTap: () => setState(() => _selectedCategory = cat),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  decoration: BoxDecoration(
                    color: _selectedCategory == cat
                        ? AppTheme.cyanAccent.withValues(alpha: 0.18)
                        : AppTheme.panelDark,
                    border: Border.all(
                      color: _selectedCategory == cat
                          ? AppTheme.cyanAccent
                          : AppTheme.panelBorder,
                      width: _selectedCategory == cat ? 2.0 : 1.2,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        cat.icon,
                        size: 14,
                        color: _selectedCategory == cat
                            ? AppTheme.cyanAccent
                            : AppTheme.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '${cat.label} (${_customCountFor(cat, pack)})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                            color: _selectedCategory == cat
                                ? AppTheme.cyanAccent
                                : AppTheme.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (cat != SpriteCategory.values.last) const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  int _customCountFor(SpriteCategory cat, CustomSpritePack pack) {
    return SpriteSlotCatalog.forCategory(cat)
        .where((s) => pack.customFileFor(s.assetPath) != null)
        .length;
  }

  void _showSourceSheet(SpriteSlot slot, AppStateProvider provider) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.panelDark,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                'SET CUSTOM SPRITE • ${slot.title.toUpperCase()}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: AppTheme.cyanAccent,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera, color: AppTheme.amberAccent),
              title: const Text(
                'Take Photo (Live Camera)',
                style: TextStyle(fontFamily: 'monospace', fontSize: 13),
              ),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _pickForSlot(slot, ImageSource.camera, provider);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: AppTheme.greenAccent),
              title: const Text(
                'Choose from Gallery',
                style: TextStyle(fontFamily: 'monospace', fontSize: 13),
              ),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _pickForSlot(slot, ImageSource.gallery, provider);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickForSlot(
    SpriteSlot slot,
    ImageSource source,
    AppStateProvider provider,
  ) async {
    final perm = source == ImageSource.camera
        ? await _permissionHelper.requestCameraPermission()
        : await _permissionHelper.requestGalleryPermission();

    if (!mounted) return;
    if (perm == DevicePermissionResult.denied) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            source == ImageSource.camera
                ? 'Camera permission denied. Allow access to capture a sprite.'
                : 'Gallery permission denied. Allow access to pick an image.',
          ),
        ),
      );
      return;
    }
    if (perm == DevicePermissionResult.permanentlyDenied) {
      await _showPermanentlyDeniedDialog(source);
      return;
    }

    setState(() => _busyAssetPath = slot.assetPath);
    try {
      final savedPath = await _cameraService.captureAndProcessSprite(
        slot: slot,
        source: source,
      );
      if (!mounted) return;
      if (savedPath == null) return; // User cancelled or unreadable image.
      await provider.setCustomSprite(slot.assetPath, savedPath);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Updated ${slot.title} sprite!')),
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load image: $err')),
      );
    } finally {
      if (mounted) {
        setState(() => _busyAssetPath = null);
      }
    }
  }

  Future<void> _showPermanentlyDeniedDialog(ImageSource source) async {
    final target = source == ImageSource.camera ? 'Camera' : 'Gallery/Photos';
    final open = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.panelDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: const BorderSide(color: AppTheme.amberAccent, width: 2),
        ),
        title: Text(
          '$target PERMISSION REQUIRED',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            color: AppTheme.amberAccent,
          ),
        ),
        content: Text(
          '$target access was permanently denied. Open App Settings to enable permission.',
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
        actions: [
          PixelButton(
            label: 'CANCEL',
            compact: true,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          PixelButton(
            label: 'OPEN SETTINGS',
            compact: true,
            filled: true,
            accentColor: AppTheme.cyanAccent,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (open == true) {
      await _permissionHelper.openDeviceAppSettings();
    }
  }

  Future<void> _revertSingleSlot(
    SpriteSlot slot,
    AppStateProvider provider,
  ) async {
    await provider.clearCustomSprite(slot.assetPath);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Reverted ${slot.title} to original sprite.')),
    );
  }

  Future<void> _confirmResetAll(AppStateProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.panelDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: const BorderSide(color: AppTheme.redAccent, width: 2),
        ),
        title: const Text(
          'REVERT ALL SPRITES?',
          style: TextStyle(fontFamily: 'monospace', color: AppTheme.redAccent),
        ),
        content: const Text(
          'This removes all custom ball, tile, and object sprites and restores originals.',
          style: TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
        actions: [
          PixelButton(
            label: 'CANCEL',
            compact: true,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          PixelButton(
            label: 'REVERT ALL',
            compact: true,
            filled: true,
            accentColor: AppTheme.redAccent,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await provider.resetAllCustomSprites();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('All sprites reverted to original.')),
        );
      }
    }
  }

  void _openDetailPreview(SpriteSlot slot, String? customPath) {
    showDialog<void>(
      context: context,
      builder: (ctx) => _SpriteDetailDialog(
        slot: slot,
        customFilePath: customPath,
      ),
    );
  }
}

class _SpriteSlotCard extends StatelessWidget {
  const _SpriteSlotCard({
    required this.slot,
    required this.customFilePath,
    required this.packEnabled,
    required this.isBusy,
    required this.onTapPreview,
    required this.onPick,
    required this.onRevert,
  });

  final SpriteSlot slot;
  final String? customFilePath;
  final bool packEnabled;
  final bool isBusy;
  final VoidCallback onTapPreview;
  final VoidCallback onPick;
  final VoidCallback? onRevert;

  @override
  Widget build(BuildContext context) {
    final hasCustom = customFilePath != null;
    final activeCustom = hasCustom && packEnabled;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.panelDark,
        border: Border.all(
          color: activeCustom ? slot.accentColor : AppTheme.panelBorder,
          width: activeCustom ? 1.8 : 1.2,
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: onTapPreview,
            child: _SpriteThumbnail(
              slot: slot,
              customFilePath: activeCustom ? customFilePath : null,
              size: 64,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            slot.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: (hasCustom
                                    ? (packEnabled
                                        ? AppTheme.greenAccent
                                        : AppTheme.amberAccent)
                                    : AppTheme.bgDark)
                                .withValues(alpha: 0.2),
                            border: Border.all(
                              color: hasCustom
                                  ? (packEnabled
                                      ? AppTheme.greenAccent
                                      : AppTheme.amberAccent)
                                  : AppTheme.panelBorder,
                            ),
                          ),
                          child: Text(
                            hasCustom
                                ? (packEnabled ? 'CUSTOM' : 'PAUSED')
                                : 'ORIG',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: hasCustom
                                  ? (packEnabled
                                      ? AppTheme.greenAccent
                                      : AppTheme.amberAccent)
                                  : AppTheme.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      slot.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: PixelButton(
                        label: isBusy
                            ? 'LOADING...'
                            : (hasCustom ? 'REPLACE' : 'CAMERA / GALLERY'),
                        compact: true,
                        icon: Icons.add_a_photo_outlined,
                        accentColor: slot.accentColor,
                        onPressed: isBusy ? null : onPick,
                      ),
                    ),
                    if (onRevert != null) ...[
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: isBusy ? null : onRevert,
                        child: Tooltip(
                          message: 'Revert to Original',
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: AppTheme.bgDark,
                              border: Border.all(color: AppTheme.redAccent),
                            ),
                            child: const Icon(
                              Icons.restore,
                              size: 16,
                              color: AppTheme.redAccent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SpriteThumbnail extends StatelessWidget {
  const _SpriteThumbnail({
    required this.slot,
    required this.customFilePath,
    required this.size,
  });

  final SpriteSlot slot;
  final String? customFilePath;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Widget fallback = Image.asset(
      slot.assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
      errorBuilder: (_, _, _) => Icon(
        slot.category.icon,
        size: size * 0.5,
        color: slot.accentColor,
      ),
    );

    final Widget inner;
    if (customFilePath != null) {
      inner = SpriteFileStore.buildFileImage(
            customFilePath!,
            width: size,
            height: size,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.none,
            errorBuilder: (_, _, _) => fallback,
          ) ??
          fallback;
    } else {
      inner = fallback;
    }

    if (slot.isCircular && customFilePath != null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: slot.accentColor, width: 2.5),
          color: AppTheme.bgDark,
        ),
        child: ClipOval(child: inner),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.bgDark,
        border: Border.all(
          color: customFilePath != null ? slot.accentColor : AppTheme.panelBorder,
          width: 1.5,
        ),
      ),
      child: inner,
    );
  }
}

/// Detail preview supporting pinch-to-zoom & double-tap zoom reset (MP-PM-10).
class _SpriteDetailDialog extends StatefulWidget {
  const _SpriteDetailDialog({
    required this.slot,
    required this.customFilePath,
  });

  final SpriteSlot slot;
  final String? customFilePath;

  @override
  State<_SpriteDetailDialog> createState() => _SpriteDetailDialogState();
}

class _SpriteDetailDialogState extends State<_SpriteDetailDialog> {
  final TransformationController _txCtrl = TransformationController();

  @override
  void dispose() {
    _txCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.panelDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: BorderSide(color: widget.slot.accentColor, width: 2),
      ),
      title: Text(
        widget.slot.title.toUpperCase(),
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 14,
          color: widget.slot.accentColor,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onDoubleTap: () => _txCtrl.value = Matrix4.identity(),
            child: Container(
              width: 220,
              height: 220,
              color: AppTheme.bgDark,
              child: InteractiveViewer(
                transformationController: _txCtrl,
                minScale: 1.0,
                maxScale: 4.0,
                child: Center(
                  child: _SpriteThumbnail(
                    slot: widget.slot,
                    customFilePath: widget.customFilePath,
                    size: 180,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            widget.customFilePath != null
                ? 'Custom 128x128 override • Pinch or double-tap to inspect'
                : 'Built-in original asset • Pinch or double-tap to inspect',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              color: AppTheme.textMuted,
            ),
          ),
        ],
      ),
      actions: [
        PixelButton(
          label: 'CLOSE',
          compact: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
