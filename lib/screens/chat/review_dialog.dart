import 'package:flutter/material.dart';
import '../../api/chat_api.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';

/// Feedback popup shown after a chat or call ends (only if the user has never
/// given feedback). "Not now" closes it; it is asked again next time.
Future<void> showReviewDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const ReviewDialog(),
  );
}

class ReviewDialog extends StatefulWidget {
  const ReviewDialog({super.key});

  @override
  State<ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<ReviewDialog> {
  static const _labels = ['', 'Poor', 'Fair', 'Good', 'Very good', 'Excellent'];
  int _rating = 0;
  final _comment = TextEditingController();
  bool _sending = false;
  bool _thanks = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_rating < 1) {
      setState(() => _error = 'Please select a star rating.');
      return;
    }
    if (_comment.text.trim().length < 3) {
      setState(() => _error = 'Please write a short feedback.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ChatApi.instance
          .submitReview(rating: _rating, comment: _comment.text.trim());
      if (!mounted) return;
      setState(() {
        _sending = false;
        _thanks = true;
      });
      await Future.delayed(const Duration(milliseconds: 2200));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      content: _thanks
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.check_circle_rounded,
                    color: AppColors.success, size: 48),
                const SizedBox(height: 10),
                Text('Thank you!', style: AppTextStyles.titleMedium),
                const SizedBox(height: 4),
                Text('Your feedback was sent for review.',
                    textAlign: TextAlign.center, style: AppTextStyles.bodySmall),
              ],
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('How was your consultation?',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.titleMedium),
                  const SizedBox(height: 4),
                  Text('Your feedback helps us improve.',
                      textAlign: TextAlign.center, style: AppTextStyles.bodySmall),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 1; i <= 5; i++)
                        IconButton(
                          key: Key('star_$i'),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => _rating = i),
                          icon: Icon(
                            i <= _rating
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 34,
                            color: i <= _rating ? Colors.amber : AppColors.textHint,
                          ),
                        ),
                    ],
                  ),
                  SizedBox(
                    height: 18,
                    child: Text(_labels[_rating],
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodySmall),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _comment,
                    maxLines: 3,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      hintText: 'Write your feedback...',
                    ),
                  ),
                  if (_error != null)
                    Text(_error!,
                        style: AppTextStyles.bodySmall
                            .copyWith(color: AppColors.danger)),
                ],
              ),
            ),
      actions: _thanks
          ? null
          : [
              TextButton(
                onPressed: _sending ? null : () => Navigator.of(context).pop(),
                child: const Text('Not now'),
              ),
              ElevatedButton(
                onPressed: _sending ? null : _submit,
                style: ElevatedButton.styleFrom(minimumSize: const Size(100, 42)),
                child: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Submit'),
              ),
            ],
    );
  }
}
