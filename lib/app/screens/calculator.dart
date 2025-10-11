import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:auto_size_text/auto_size_text.dart';
import 'dart:ui';

// Main Calculator Screen Widget
class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  // --- Calculator State ---
  String _currentInput = '0';
  String _history = '';
  double _num1 = 0;
  String _operator = '';
  bool _isOperatorJustPressed = false;

  // --- Button Press Handler ---
  void _onButtonPressed(String buttonText) {
    setState(() {
      if ('0123456789'.contains(buttonText)) {
        _handleNumber(buttonText);
      } else if (buttonText == '.') {
        _addDecimal();
      } else if (buttonText == 'C') {
        _clear();
      } else if (buttonText == '+' ||
          buttonText == '−' ||
          buttonText == '×' ||
          buttonText == '÷') {
        _handleOperator(buttonText);
      } else if (buttonText == '=') {
        _calculate();
      } else if (buttonText == '%') {
        _applyPercent();
      }
    });
  }

  // --- Backspace Handler ---
  void _backspace() {
    setState(() {
      if (_currentInput.length > 1) {
        _currentInput = _currentInput.substring(0, _currentInput.length - 1);
      } else {
        _currentInput = '0';
      }
    });
  }

  // --- Handler Functions ---
  void _handleNumber(String num) {
    if (_currentInput == '0' || _isOperatorJustPressed) {
      _currentInput = num;
      _isOperatorJustPressed = false;
    } else {
      _currentInput += num;
    }
  }

  void _handleOperator(String op) {
    if (_operator.isNotEmpty && !_isOperatorJustPressed) {
      _calculate(isContinuation: true);
    }
    _num1 = double.tryParse(_currentInput) ?? 0;
    _operator = op;
    _history = '${_formatNumber(_num1)} $_operator';
    _isOperatorJustPressed = true;
  }

  void _calculate({bool isContinuation = false}) {
    if (_operator.isEmpty) return;

    double num2 = double.tryParse(_currentInput) ?? 0;
    double result = 0;

    switch (_operator) {
      case '+':
        result = _num1 + num2;
        break;
      case '−':
        result = _num1 - num2;
        break;
      case '×':
        result = _num1 * num2;
        break;
      case '÷':
        if (num2 == 0) {
          _currentInput = 'Error';
          _history = '';
          _operator = '';
          return;
        }
        result = _num1 / num2;
        break;
    }

    _history = '${_formatNumber(_num1)} $_operator ${_formatNumber(num2)} =';
    _currentInput = _formatNumber(result);

    if (isContinuation) {
      _num1 = result;
    } else {
      _operator = '';
    }
  }

  void _clear() {
    _currentInput = '0';
    _history = '';
    _num1 = 0;
    _operator = '';
    _isOperatorJustPressed = false;
  }

  void _addDecimal() {
    if (_isOperatorJustPressed) {
      _currentInput = '0.';
      _isOperatorJustPressed = false;
      return;
    }
    if (!_currentInput.contains('.')) {
      _currentInput += '.';
    }
  }

  void _applyPercent() {
    double value = (double.tryParse(_currentInput) ?? 0) / 100;
    _currentInput = _formatNumber(value);
  }

  // --- Formatting Function ---
  String _formatNumber(double number) {
    if (number == number.truncate()) {
      return number.truncate().toString();
    }
    // Limit decimals and remove trailing zeros
    return number
        .toStringAsFixed(8)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    // Theme-aware colors based on the design
    final Color bgColor = isDarkMode ? const Color(0xFF181818) : Colors.white;
    final Color displayTextColor = isDarkMode ? Colors.white : Colors.black;
    final Color historyTextColor =
        isDarkMode ? Colors.grey.shade400 : Colors.grey.shade700;

    final Color numBtnBgColor =
        isDarkMode ? const Color(0xFF2E2E2E) : const Color(0xFFF2F2F2);
    final Color numBtnTextColor = isDarkMode ? Colors.white : Colors.black;

    final Color opBtnBgColor = const Color(0xFF28A745); // Green for operators
    final Color opBtnTextColor = Colors.white;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        title: Text('Calculator',
            style: GoogleFonts.inter(
                fontWeight: FontWeight.bold, color: displayTextColor)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, color: displayTextColor),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
          child: Column(
            children: [
              // --- Display Area ---
              Expanded(
                flex: 2,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      AutoSizeText(
                        _history,
                        maxLines: 1,
                        style: GoogleFonts.inter(
                            fontSize: 32, color: historyTextColor),
                      ),
                      const SizedBox(height: 16),
                      AutoSizeText(
                        _currentInput == "Error"
                            ? "Error"
                            : _formatNumber(
                                double.tryParse(_currentInput) ?? 0),
                        maxLines: 1,
                        minFontSize: 40,
                        textAlign: TextAlign.right,
                        style: GoogleFonts.inter(
                            fontSize: 80,
                            fontWeight: FontWeight.bold,
                            color: displayTextColor),
                      ),
                    ],
                  ),
                ),
              ),
              // --- Button Grid Area ---
              Expanded(
                flex: 3,
                child: Column(
                  children: [
                    Expanded(
                        child: Row(children: [
                      _ModernCalcButton('C', numBtnBgColor, numBtnTextColor,
                          _onButtonPressed),
                      _ModernCalcButton.icon(Icons.backspace_outlined,
                          numBtnBgColor, numBtnTextColor, _backspace),
                      _ModernCalcButton('%', numBtnBgColor, numBtnTextColor,
                          _onButtonPressed),
                      _ModernCalcButton(
                          '÷', opBtnBgColor, opBtnTextColor, _onButtonPressed),
                    ])),
                    Expanded(
                        child: Row(children: [
                      _ModernCalcButton('7', numBtnBgColor, numBtnTextColor,
                          _onButtonPressed),
                      _ModernCalcButton('8', numBtnBgColor, numBtnTextColor,
                          _onButtonPressed),
                      _ModernCalcButton('9', numBtnBgColor, numBtnTextColor,
                          _onButtonPressed),
                      _ModernCalcButton(
                          '×', opBtnBgColor, opBtnTextColor, _onButtonPressed),
                    ])),
                    Expanded(
                        child: Row(children: [
                      _ModernCalcButton('4', numBtnBgColor, numBtnTextColor,
                          _onButtonPressed),
                      _ModernCalcButton('5', numBtnBgColor, numBtnTextColor,
                          _onButtonPressed),
                      _ModernCalcButton('6', numBtnBgColor, numBtnTextColor,
                          _onButtonPressed),
                      _ModernCalcButton(
                          '−', opBtnBgColor, opBtnTextColor, _onButtonPressed),
                    ])),
                    Expanded(
                        child: Row(children: [
                      _ModernCalcButton('1', numBtnBgColor, numBtnTextColor,
                          _onButtonPressed),
                      _ModernCalcButton('2', numBtnBgColor, numBtnTextColor,
                          _onButtonPressed),
                      _ModernCalcButton('3', numBtnBgColor, numBtnTextColor,
                          _onButtonPressed),
                      _ModernCalcButton(
                          '+', opBtnBgColor, opBtnTextColor, _onButtonPressed),
                    ])),
                    Expanded(
                        child: Row(children: [
                      _ModernCalcButton(
                          '0', numBtnBgColor, numBtnTextColor, _onButtonPressed,
                          flex: 2),
                      _ModernCalcButton('.', numBtnBgColor, numBtnTextColor,
                          _onButtonPressed),
                      _ModernCalcButton(
                          '=', opBtnBgColor, opBtnTextColor, _onButtonPressed),
                    ])),
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- Custom Animated Button Widget ---
class _ModernCalcButton extends StatefulWidget {
  final String? text;
  final IconData? icon;
  final Color bgColor;
  final Color textColor;
  final Function(String)? onTextPressed;
  final VoidCallback? onIconPressed;
  final int flex;

  const _ModernCalcButton(
      this.text, this.bgColor, this.textColor, this.onTextPressed,
      {this.flex = 1, super.key})
      : icon = null,
        onIconPressed = null;

  const _ModernCalcButton.icon(
      this.icon, this.bgColor, this.textColor, this.onIconPressed,
      {this.flex = 1, super.key})
      : text = null,
        onTextPressed = null;

  @override
  State<_ModernCalcButton> createState() => _ModernCalcButtonState();
}

class _ModernCalcButtonState extends State<_ModernCalcButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: widget.flex,
      child: Padding(
        padding: const EdgeInsets.all(6.0),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _isPressed = true),
          onTapUp: (_) {
            Future.delayed(const Duration(milliseconds: 150), () {
              if (mounted) setState(() => _isPressed = false);
            });
            widget.onTextPressed?.call(widget.text!);
            widget.onIconPressed?.call();
          },
          onTapCancel: () => setState(() => _isPressed = false),
          child: AnimatedScale(
            scale: _isPressed ? 0.9 : 1.0,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                  color: widget.bgColor,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: _isPressed
                      ? []
                      : [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            blurRadius: 10,
                            offset: const Offset(0, 5),
                          )
                        ]),
              child: Center(
                child: widget.text != null
                    ? Text(
                        widget.text!,
                        style: GoogleFonts.inter(
                          fontSize: 28,
                          fontWeight: FontWeight.w600,
                          color: widget.textColor,
                        ),
                      )
                    : Icon(
                        widget.icon!,
                        color: widget.textColor,
                        size: 28,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
