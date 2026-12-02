import 'package:flutter/material.dart';

class CustomServoButton extends StatelessWidget {
  final String textLeftButton;
  final String textRightButton;
  final Color colorLeftButton;
  final Color colorRightButton;
  final VoidCallback onTapLeftButton;
  final VoidCallback onTapRightButton;

  const CustomServoButton({
    super.key,
    required this.textLeftButton,
    required this.textRightButton,
    required this.colorLeftButton,
    required this.colorRightButton,
    required this.onTapLeftButton,
    required this.onTapRightButton,
  });

  Widget _button(String text, Color color, VoidCallback onTap) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
        backgroundColor: color,
      ),
      onPressed: onTap,
      child: Text(text, style: const TextStyle(color: Colors.white)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _button(textLeftButton, colorLeftButton, onTapLeftButton),
        const SizedBox(width: 20),
        _button(textRightButton, colorRightButton, onTapRightButton),
      ],
    );
  }
}
