import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../models/inquiry_model.dart';
import '../../../providers/inquiry_provider.dart';
import '../../../providers/activity_log_provider.dart';
import '../../../providers/notification_provider.dart';

Future<void> showAddLeadDialog(BuildContext context) async {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    transitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (context, animation, secondaryAnimation) {
      return const _AddLeadDialogContent();
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curvedAnimation = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curvedAnimation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1.0).animate(curvedAnimation),
          child: child,
        ),
      );
    },
  );
}

class _AddLeadDialogContent extends ConsumerStatefulWidget {
  const _AddLeadDialogContent();

  @override
  ConsumerState<_AddLeadDialogContent> createState() =>
      _AddLeadDialogContentState();
}

class _AddLeadDialogContentState extends ConsumerState<_AddLeadDialogContent> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _detailsController = TextEditingController();

  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _detailsController.dispose();
    super.dispose();
  }

  void _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    final newLead = InquiryModel(
      id: '',
      clientName: _nameController.text.trim(),
      clientEmail: _emailController.text.trim(),
      clientPhone: _phoneController.text.trim(),
      projectName: _detailsController.text.trim().isNotEmpty
          ? _detailsController.text.trim()
          : 'New Lead',
      details: _detailsController.text.trim(),
      status: 'New',
      createdAt: DateTime.now(),
    );

    // Save to API
    await ref.read(leadsProvider.notifier).addLead(newLead);

    // Add Activity Log
    await ref
        .read(activityLogProvider.notifier)
        .addLog(
          module: 'Lead',
          description: 'Added new lead: ${newLead.clientName}',
          performedBy: 'Admin',
        );

    // Create Notification
    ref
        .read(notificationProvider.notifier)
        .addNotification(
          AppNotification(
            title: 'New Lead Created',
            message: 'Lead for ${newLead.clientName} added.',
            category: 'Leads',
            icon: Icons.person_add,
            time: 'Just now',
          ),
        );

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 500,
        padding: const EdgeInsets.all(24),
        child: FocusableActionDetector(
          autofocus: true,
          shortcuts: {
            LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.enter):
                const ActivateIntent(),
            LogicalKeySet(LogicalKeyboardKey.enter): const ActivateIntent(),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (intent) {
                _save();
                return null;
              },
            ),
          },
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Add New Lead',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _nameController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Client Name *',
                    hintText: 'e.g. Rahul Sharma',
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) {
                    final trimmed = (val ?? '').trim();
                    if (trimmed.isEmpty) return 'Client Name is required';
                    if (RegExp(r'^\d+$').hasMatch(trimmed)) return 'Client Name cannot be a number';
                    if (!RegExp(r"^[A-Za-z][A-Za-z .'-]{1,49}$").hasMatch(trimmed)) {
                      return 'Enter a valid name (letters only)';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _emailController,
                  decoration: const InputDecoration(
                    labelText: 'Email Address',
                    hintText: 'e.g. rahul@example.com',
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) {
                    final trimmed = (val ?? '').trim();
                    if (trimmed.isNotEmpty && !RegExp(r'^[\w\.\-\+]+@[\w\-]+\.[a-zA-Z]{2,}$').hasMatch(trimmed)) {
                      return 'Enter a valid email address';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone Number',
                    hintText: 'e.g. 9876543210',
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) {
                    final phone = (val ?? '').trim().replaceAll(RegExp(r'[\s\-\(\)\+]'), '').replaceFirst(RegExp(r'^91'), '');
                    final email = _emailController.text.trim();
                    if (phone.isEmpty && email.isEmpty) {
                      return 'Add at least one phone or email';
                    }
                    if (phone.isNotEmpty && !RegExp(r'^[6-9]\d{9}$').hasMatch(phone)) {
                      return 'Enter valid 10-digit Indian phone number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _detailsController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Inquiry Details / Notes',
                    hintText: 'Describe project requirements...',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: _isSaving ? null : _save,
                      child: _isSaving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Save Lead'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
