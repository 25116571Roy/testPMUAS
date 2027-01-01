import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

/// Outcome of a runtime device permission check (MP-PM-10 `izin_perangkat` pattern).
enum DevicePermissionResult {
  granted,
  denied,
  permanentlyDenied,
}

typedef PermissionStatusChecker = Future<PermissionStatus> Function();
typedef AppSettingsOpener = Future<bool> Function();

/// Centralized runtime permission handler enforcing Least Privilege for camera & gallery access.
class DevicePermissionHelper {
  DevicePermissionHelper({
    PermissionStatusChecker? requestCamera,
    PermissionStatusChecker? requestPhotos,
    PermissionStatusChecker? requestStorage,
    AppSettingsOpener? openSettings,
    this.platformOverride,
  })  : _requestCamera = requestCamera ?? (() => Permission.camera.request()),
        _requestPhotos = requestPhotos ?? (() => Permission.photos.request()),
        _requestStorage = requestStorage ?? (() => Permission.storage.request()),
        _openSettings = openSettings ?? openAppSettings;

  final PermissionStatusChecker _requestCamera;
  final PermissionStatusChecker _requestPhotos;
  final PermissionStatusChecker _requestStorage;
  final AppSettingsOpener _openSettings;
  final TargetPlatform? platformOverride;

  TargetPlatform get _platform => platformOverride ?? defaultTargetPlatform;

  bool get _isMobilePlatform =>
      !kIsWeb &&
      (_platform == TargetPlatform.android || _platform == TargetPlatform.iOS);

  /// Requests Camera runtime permission right when user picks Camera (least privilege).
  Future<DevicePermissionResult> requestCameraPermission() async {
    if (!_isMobilePlatform) {
      return DevicePermissionResult.granted;
    }
    final status = await _requestCamera();
    return _mapStatus(status);
  }

  /// Requests Gallery/Photos permission right when user picks Gallery (Android 13+ photos or legacy storage).
  Future<DevicePermissionResult> requestGalleryPermission() async {
    if (!_isMobilePlatform) {
      return DevicePermissionResult.granted;
    }
    final photosStatus = await _requestPhotos();
    if (_isGranted(photosStatus)) {
      return DevicePermissionResult.granted;
    }
    if (photosStatus.isPermanentlyDenied || photosStatus.isRestricted) {
      return DevicePermissionResult.permanentlyDenied;
    }
    if (_platform == TargetPlatform.android) {
      final storageStatus = await _requestStorage();
      if (_isGranted(storageStatus)) {
        return DevicePermissionResult.granted;
      }
      if (storageStatus.isPermanentlyDenied || storageStatus.isRestricted) {
        return DevicePermissionResult.permanentlyDenied;
      }
    }
    return DevicePermissionResult.denied;
  }

  Future<bool> openDeviceAppSettings() => _openSettings();

  bool _isGranted(PermissionStatus s) => s.isGranted || s.isLimited;

  DevicePermissionResult _mapStatus(PermissionStatus s) {
    if (_isGranted(s)) return DevicePermissionResult.granted;
    if (s.isPermanentlyDenied || s.isRestricted) {
      return DevicePermissionResult.permanentlyDenied;
    }
    return DevicePermissionResult.denied;
  }
}
