import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'auth/model_download_screen.dart';
import 'auth/registration_screen.dart';
import 'auth/set_pin_screen.dart';
import 'auth/enter_pin_screen.dart';
import '../services/network_download_service.dart';
import '../services/auth_service.dart';
import '../services/app_service.dart'; // NEW: Import AppService

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    _startInitialization();
  }

  void _startInitialization() async {
    // 1. Initial visual progress animation
    for (int i = 0; i <= 80; i++) {
      await Future.delayed(const Duration(milliseconds: 15));
      if (mounted) setState(() => _progress = i / 100);
    }

    // 2. Check model status
    final downloadService = NetworkDownloadService();
    final isDownloaded = await downloadService.wasDownloadCompleted();
    final isReady = isDownloaded || await downloadService.isDefaultModelReady();

    // 3. NEW: If models are ready, wake up the Native AI Engine immediately
    if (isReady) {
      // This loads the 2.7GB model into RAM while the splash screen is still visible
      await AppService().initializeAiEngine();
    }

    // 4. Check Auth Status
    final authService = AuthService();
    final isRegistered = await authService.isRegistered();
    final hasPin = await authService.hasPin();

    // 5. Finalize progress animation
    for (int i = 81; i <= 100; i++) {
      await Future.delayed(const Duration(milliseconds: 10));
      if (mounted) setState(() => _progress = i / 100);
    }

    // 6. Navigation Logic
    if (mounted) {
      if (!isReady) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const ModelDownloadScreen()),
        );
      } else if (!isRegistered) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const RegistrationScreen()),
        );
      } else if (!hasPin) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const SetPinScreen()),
        );
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const EnterPinScreen()),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF468F82);
    const backgroundDark = Color(0xFF0A1825);

    return Scaffold(
      backgroundColor: backgroundDark,
      body: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 1.0,
                  colors: [
                    primaryColor.withOpacity(0.12),
                    backgroundDark,
                    backgroundDark,
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                const Spacer(),
                Center(
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF468F82), Color(0xFF2E7063)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: primaryColor.withOpacity(0.4),
                          blurRadius: 40,
                          spreadRadius: 10,
                        ),
                      ],
                    ),
                    child: const Icon(Icons.auto_awesome,
                        color: Colors.white, size: 56),
                  )
                      .animate()
                      .fadeIn(duration: 800.ms)
                      .scale(
                          begin: const Offset(0.8, 0.8),
                          end: const Offset(1, 1)),
                ),
                const SizedBox(height: 48),
                Text(
                  'EdgeMind',
                  style: GoogleFonts.inter(
                    fontSize: 36,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: -1,
                  ),
                ).animate().fadeIn(delay: 200.ms).moveY(begin: 10, end: 0),
                const SizedBox(height: 8),
                Text(
                  'ON-DEVICE AI  •  FULLY PRIVATE',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 3,
                    color: primaryColor.withOpacity(0.8),
                  ),
                ).animate().fadeIn(delay: 400.ms),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 48),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Initializing Core',
                            style: GoogleFonts.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withOpacity(0.4),
                            ),
                          ),
                          Text(
                            '${(_progress * 100).toInt()}%',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: primaryColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: _progress,
                          minHeight: 3,
                          backgroundColor: primaryColor.withOpacity(0.1),
                          valueColor:
                              const AlwaysStoppedAnimation(primaryColor),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.lock, size: 14, color: Colors.white38),
                    const SizedBox(width: 8),
                    Text(
                      'SECURE PIN ACCESS ENABLED',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        color: Colors.white38,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                Container(
                  width: 120,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}