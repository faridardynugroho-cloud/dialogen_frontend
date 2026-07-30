import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config/app_config.dart';
import '../services/uuid_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _version = '...';
  String _buildNumber = '';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() {
      _version = info.version;
      _buildNumber = info.buildNumber;
    });
  }

  Future<void> _openUrl(String path) async {
    HapticFeedback.selectionClick();
    final uri = Uri.parse('${AppConfig.websiteUrl}$path');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak bisa membuka halaman.')),
      );
    }
  }

    Future<void> _openFeedbackUrl() async {
   HapticFeedback.selectionClick();
   final deviceUuid = await UuidService.getOrCreate();
   final uri = Uri.parse('${AppConfig.websiteUrl}/feedback').replace(
     queryParameters: {
       'version': _version,
       'build': _buildNumber,
       'platform': Theme.of(context).platform == TargetPlatform.iOS ? 'ios' : 'android',
       'uuid': deviceUuid,
     },
   );
   if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
     if (!mounted) return;
     ScaffoldMessenger.of(context).showSnackBar(
       const SnackBar(content: Text('Tidak bisa membuka halaman.')),
     );
   }
 }

  void _copyDebugInfo() {
    HapticFeedback.mediumImpact();
    final debugInfo =
        'Dialogen\nVersion: $_version\nBuild: $_buildNumber\nAPI: ${AppConfig.websiteUrl}';
    Clipboard.setData(ClipboardData(text: debugInfo));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Info debug disalin ke clipboard.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        foregroundColor: const Color(0xFF201658),
        title: const Text(
          'Pengaturan',
          style: TextStyle(
            color: Color(0xFF201658),
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          _sectionLabel('Informasi'),
          _tile(
            icon: Icons.language_rounded,
            iconColor: const Color(0xFF059669),
            bgColor: const Color(0xFFD1FAE5),
            title: 'Tentang Dialogen',
            onTap: () => _openUrl('/about'),
          ),
          _tile(
            icon: Icons.privacy_tip_outlined,
            iconColor: const Color(0xFF201658),
            bgColor: const Color(0xFFEDE9FE),
            title: 'Kebijakan Privasi',
            onTap: () => _openUrl('/privacy-policy'),
          ),
          _tile(
            icon: Icons.description_outlined,
            iconColor: const Color(0xFFD97706),
            bgColor: const Color(0xFFFEF3C7),
            title: 'Syarat & Ketentuan',
            onTap: () => _openUrl('/terms'),
          ),
          _tile(
            icon: Icons.bug_report_outlined,
            iconColor: const Color(0xFFDC2626),
            bgColor: const Color(0xFFFFE4E4),
            title: 'Laporkan Bug / Kirim Masukan',
            onTap: _openFeedbackUrl,
          ),
          const SizedBox(height: 8),
          _sectionLabel('Lainnya'),
          ListTile(
            onLongPress: _copyDebugInfo,
            leading: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.smartphone_outlined,
                size: 18,
                color: Color(0xFF6B7280),
              ),
            ),
            title: const Text(
              'Versi Aplikasi',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFF111827),
              ),
            ),
            subtitle: Text(
              'v$_version${_buildNumber.isNotEmpty ? "$_buildNumber" : ""}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Color(0xFF9CA3AF),
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _tile({
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required String title,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 18, color: iconColor),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: Color(0xFF111827),
        ),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: Color(0xFF9CA3AF),
      ),
    );
  }
}
