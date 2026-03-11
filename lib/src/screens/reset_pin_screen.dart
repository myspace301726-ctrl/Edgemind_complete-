import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ResetPinScreen extends StatefulWidget {
  const ResetPinScreen({super.key});

  @override
  State<ResetPinScreen> createState() => _ResetPinScreenState();
}

class _ResetPinScreenState extends State<ResetPinScreen> {
  final TextEditingController _oldController = TextEditingController();
  final TextEditingController _newController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  String? _error;
  bool _success = false;

  Future<void> _submit() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString('user_pin') ?? '';
    if (_oldController.text != stored) {
      setState(() => _error = 'Current PIN is incorrect.');
      return;
    }
    if (_newController.text.length != 4) {
      setState(() => _error = 'New PIN must be 4 digits.');
      return;
    }
    if (_newController.text != _confirmController.text) {
      setState(() => _error = 'New PINs do not match.');
      return;
    }
    await prefs.setString('user_pin', _newController.text);
    setState(() {
      _success = true;
      _error = null;
    });
    await Future.delayed(const Duration(seconds: 1));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF468F82);
    return Scaffold(
      backgroundColor: const Color(0xFF0A1825),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text('Reset PIN',
            style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 24),
            _pinField(_oldController, 'Current PIN'),
            const SizedBox(height: 16),
            _pinField(_newController, 'New PIN'),
            const SizedBox(height: 16),
            _pinField(_confirmController, 'Confirm New PIN'),
            const SizedBox(height: 24),
            if (_error != null)
              Text(_error!,
                      style: GoogleFonts.inter(
                          color: Colors.redAccent, fontSize: 13))
                  .animate()
                  .shake(),
            if (_success)
              Text('PIN updated!',
                  style: GoogleFonts.inter(
                      color: Colors.greenAccent, fontSize: 13)),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: Text('Update PIN',
                    style: GoogleFonts.inter(
                        fontWeight: FontWeight.bold, fontSize: 15)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pinField(TextEditingController c, String label) {
    return TextField(
      controller: c,
      obscureText: true,
      keyboardType: TextInputType.number,
      maxLength: 4,
      style: GoogleFonts.inter(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.inter(color: Colors.white54),
        counterStyle: const TextStyle(color: Colors.white24),
        filled: true,
        fillColor: Colors.white.withOpacity(0.06),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: Colors.white.withOpacity(0.1))),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: Colors.white.withOpacity(0.1))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF468F82))),
      ),
    );
  }
}
