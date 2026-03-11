import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../components/aurora_background.dart';
import '../../services/auth_service.dart';
import '../../app.dart';
import 'forgot_pin_screen.dart';

class EnterPinScreen extends StatefulWidget {
  const EnterPinScreen({super.key});

  @override
  State<EnterPinScreen> createState() => _EnterPinScreenState();
}

class _EnterPinScreenState extends State<EnterPinScreen> {
  final _authService = AuthService();
  String _pin = '';
  String _errorMessage = '';
  bool _isLocked = false;
  int _lockSeconds = 0;
  bool _hasErrorAnimation = false;

  void _handleKeyPress(String key) {
    if (_isLocked) return;

    setState(() {
      _errorMessage = '';
      _hasErrorAnimation = false;

      if (key == 'backspace') {
        if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
      } else {
        if (_pin.length < 6) _pin += key;
        if (_pin.length >= 4) {
          // Typically auto-submit if it's 4 digits, but for 4-6 we might need a confirm button.
          // Let's rely on a check to determine if the PIN length matches the stored hash
          // but unfortunately hash length isn't exposed.
          // Wait for explicit "submit" if user has variable length, or just auto-submit at 6.
        }
      }
    });
  }

  void _submit() async {
    if (_pin.length < 4) return;

    final result = await _authService.validatePin(_pin);

    if (mounted) {
      if (result.ok) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const ChatApp()),
        );
      } else {
        setState(() {
          if (result.locked) {
            _isLocked = true;
            _lockSeconds = result.lockSeconds;
            _errorMessage = 'Too many attempts. Locked for $_lockSeconds seconds.';
          } else {
            _errorMessage = 'Incorrect PIN. ${result.remaining} attempts remaining.';
            _pin = '';
            _hasErrorAnimation = true;
          }
        });

        if (result.locked) _startLockoutTimer();
      }
    }
  }

  void _startLockoutTimer() async {
    while (_lockSeconds > 0 && mounted) {
      await Future.delayed(const Duration(seconds: 1));
      if (mounted) {
        setState(() {
          _lockSeconds--;
          _errorMessage = 'Too many attempts. Locked for $_lockSeconds seconds.';
          if (_lockSeconds <= 0) {
            _isLocked = false;
            _errorMessage = '';
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AuroraBackground(),
          SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock_outline, size: 48, color: Color(0xFF468F82)),
                const SizedBox(height: 16),
                Text(
                  'Enter PIN',
                  style: GoogleFonts.inter(fontSize: 24, color: Colors.white, fontWeight: FontWeight.bold),
                ),
                if (_errorMessage.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(_errorMessage, style: const TextStyle(color: Colors.redAccent)).animate(target: _hasErrorAnimation ? 1 : 0).shake(hz: 4, curve: Curves.easeInOutCubic),
                ] else const SizedBox(height: 24), // Maintain spacing

                const SizedBox(height: 32),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    6,
                    (index) => Container(
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: index < _pin.length ? const Color(0xFF468F82) : Colors.white24,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 48),
                _buildKeypad(),
                const SizedBox(height: 24),
                if (_pin.length >= 4 && !_isLocked)
                  TextButton(
                    onPressed: _submit,
                    child: Text('Unlock', style: GoogleFonts.inter(fontSize: 18, color: Colors.white)),
                  ),
                TextButton(
                  onPressed: () {
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ForgotPinScreen()));
                  },
                  child: const Text('Forgot PIN?', style: TextStyle(color: Colors.white54)),
                )
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKeypad() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 3; i++) _buildRow([i * 3 - 2, i * 3 - 1, i * 3]),
        _buildRow([-1, 0, -2]),
      ],
    );
  }

  Widget _buildRow(List<int> keys) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: keys.map((k) {
        if (k == -1) return const SizedBox(width: 80, height: 80);
        if (k == -2) {
          return SizedBox(
            width: 80,
            height: 80,
            child: IconButton(
              icon: const Icon(Icons.backspace_outlined, color: Colors.white),
              onPressed: () => _handleKeyPress('backspace'),
            ),
          );
        }
        return Container(
          width: 80,
          height: 80,
          margin: const EdgeInsets.all(4),
          child: TextButton(
            style: TextButton.styleFrom(
              shape: const CircleBorder(),
              backgroundColor: Colors.white.withValues(alpha: 0.1),
            ),
            onPressed: () => _handleKeyPress(k.toString()),
            child: Text(
              k.toString(),
              style: GoogleFonts.inter(fontSize: 28, color: Colors.white),
            ),
          ),
        );
      }).toList(),
    );
  }
}
