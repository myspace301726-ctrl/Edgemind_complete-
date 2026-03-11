import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../components/aurora_background.dart';
import '../../services/auth_service.dart';
import '../../app.dart';

class SetPinScreen extends StatefulWidget {
  const SetPinScreen({super.key});

  @override
  State<SetPinScreen> createState() => _SetPinScreenState();
}

class _SetPinScreenState extends State<SetPinScreen> {
  final _authService = AuthService();
  String _pin = '';
  String _confirmPin = '';
  bool _isConfirming = false;
  String _errorMessage = '';

  void _handleKeyPress(String key) {
    setState(() {
      _errorMessage = '';
      if (key == 'backspace') {
        if (_isConfirming) {
          if (_confirmPin.isNotEmpty) _confirmPin = _confirmPin.substring(0, _confirmPin.length - 1);
        } else {
          if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
        }
      } else {
        if (_isConfirming) {
          if (_confirmPin.length < 6) _confirmPin += key;
          if (_confirmPin.length >= 4 && _confirmPin.length == _pin.length) {
             _validateAndSave();
          }
        } else {
          if (_pin.length < 6) _pin += key;
        }
      }
    });
  }

  void _nextStep() {
    if (_pin.length < 4) {
      setState(() => _errorMessage = 'PIN must be at least 4 digits');
      return;
    }
    setState(() {
      _isConfirming = true;
      _errorMessage = '';
    });
  }

  void _validateAndSave() async {
    if (_pin == _confirmPin) {
      await _authService.setPin(_pin);
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const ChatApp()),
        );
      }
    } else {
      setState(() {
        _errorMessage = 'PINs do not match. Try again.';
        _pin = '';
        _confirmPin = '';
        _isConfirming = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentPin = _isConfirming ? _confirmPin : _pin;
    final maxLen = _isConfirming ? _pin.length : 6;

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
                  _isConfirming ? 'Confirm PIN' : 'Set a Secure PIN',
                  style: GoogleFonts.inter(fontSize: 24, color: Colors.white, fontWeight: FontWeight.bold),
                ),
                if (_errorMessage.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(_errorMessage, style: const TextStyle(color: Colors.redAccent)),
                ],
                const SizedBox(height: 32),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    maxLen == 6 ? 6 : maxLen,
                    (index) => Container(
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: index < currentPin.length ? const Color(0xFF468F82) : Colors.white24,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 48),
                _buildKeypad(),
                if (!_isConfirming && _pin.length >= 4) ...[
                  const SizedBox(height: 24),
                  TextButton(
                    onPressed: _nextStep,
                    child: Text('Next', style: GoogleFonts.inter(color: Colors.white, fontSize: 18)),
                  ),
                ],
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
        _buildRow([-1, 0, -2]), // -1 empty, -2 backspace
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
