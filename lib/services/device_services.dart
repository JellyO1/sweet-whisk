import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_exception.dart';

class PickedContact {
  const PickedContact({this.id, required this.name, this.phone});

  final String? id;
  final String name;
  final String? phone;
}

class PickedDocument {
  const PickedDocument({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// Thin boundary around platform plugins so screens and tests can replace
/// contacts, sharing, file picking and external links with fakes.
abstract class DeviceServices {
  bool get supportsContactPicker;

  Future<PickedContact?> pickContact();

  Future<PickedDocument?> pickBackupFile();

  Future<void> shareTextFile({
    required String fileName,
    required String content,
    required String subject,
    required String mimeType,
  });

  Future<bool> openExternalUrl(String url);

  Future<bool> openPhone(String phone);

  Future<String> appVersion();
}

class PluginDeviceServices implements DeviceServices {
  @override
  bool get supportsContactPicker => Platform.isAndroid || Platform.isIOS;

  @override
  Future<PickedContact?> pickContact() async {
    if (!supportsContactPicker) {
      throw const AppException('contacts_unavailable');
    }
    try {
      Contact? contact;
      if (Platform.isAndroid) {
        var status = await FlutterContacts.permissions.check(PermissionType.read);
        if (status == PermissionStatus.notDetermined ||
            status == PermissionStatus.denied) {
          status = await FlutterContacts.permissions.request(PermissionType.read);
        }
        final granted = status == PermissionStatus.granted ||
            status == PermissionStatus.limited;
        // Asking for phone properties needs READ_CONTACTS on Android. If the
        // user declines, the permissionless picker still returns name and id.
        contact = await FlutterContacts.native.showPicker(
          properties: granted ? {ContactProperty.phone} : null,
        );
      } else {
        // On iOS the native picker can return phone numbers without asking for
        // full contacts access.
        contact = await FlutterContacts.native.showPicker(
          properties: {ContactProperty.phone},
        );
      }
      if (contact == null) return null;
      String? phone;
      if (contact.phones.isNotEmpty) {
        final preferred = contact.phones.firstWhere(
          (p) => p.isPrimary == true,
          orElse: () => contact!.phones.first,
        );
        phone = preferred.number.trim();
        if (phone.isEmpty) phone = null;
      }
      final displayName = (contact.displayName ?? '').trim();
      return PickedContact(
        id: contact.id,
        name: displayName.isEmpty ? (phone ?? '') : displayName,
        phone: phone,
      );
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException('contact_pick_failed');
    }
  }

  @override
  Future<PickedDocument?> pickBackupFile() async {
    PlatformFile? file;
    try {
      // Any file type is accepted so backup JSON files can be chosen even when
      // a provider does not assign them an application/json MIME type.
      file = await FilePicker.pickFile(type: FileType.any);
    } catch (_) {
      throw const AppException('file_pick_failed');
    }
    if (file == null) return null;
    try {
      final bytes = await file.readAsBytes();
      return PickedDocument(name: file.name, bytes: bytes);
    } catch (_) {
      throw const AppException('file_read_failed');
    }
  }

  @override
  Future<void> shareTextFile({
    required String fileName,
    required String content,
    required String subject,
    required String mimeType,
  }) async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File(p.join(dir.path, fileName));
      await file.writeAsString(content, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, name: fileName, mimeType: mimeType)],
          subject: subject,
          title: subject,
          fileNameOverrides: [fileName],
        ),
      );
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException('share_failed');
    }
  }

  @override
  Future<bool> openExternalUrl(String url) async {
    try {
      return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openPhone(String phone) async {
    try {
      final uri = Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'\s+'), ''));
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String> appVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version;
    } catch (_) {
      return '1.0.0';
    }
  }
}
