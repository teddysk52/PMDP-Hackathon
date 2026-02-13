import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../theme.dart';

/// Full-screen passenger display screen – shows announcement in large text
/// for passengers to read directly from the driver's phone.
class PassengerDisplayScreen extends StatelessWidget {
  final String content;

  const PassengerDisplayScreen({super.key, required this.content});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        title: const Text('Displej pro cestující'),
        actions: [
          IconButton(
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              // Big header
              Container(
                width: double.infinity,
                color: AppTheme.primary,
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: const Column(
                  children: [
                    Icon(Icons.info_rounded, color: Colors.white, size: 40),
                    SizedBox(height: 8),
                    Text(
                      'INFORMACE PRO CESTUJÍCÍ',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              // Message content – big text
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  content,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                    height: 1.4,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const Divider(indent: 40, endIndent: 40),
              const SizedBox(height: 16),
              // QR code
              const Text(
                'Naskenujte pro podrobnosti',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              QrImageView(
                data: content,
                version: QrVersions.auto,
                size: 180,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: AppTheme.primary,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 24),
              // PMDP branding
              const Text(
                'PMDP • Krizový asistent',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}
