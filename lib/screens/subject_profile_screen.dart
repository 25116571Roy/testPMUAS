import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../providers/app_state_provider.dart';
import '../utils/app_logger.dart';
import '../utils/validators.dart';
import '../widgets/custom_text_field.dart';

/// StatefulWidget form for configuring the Lab Subject profile (MP-PM-03 & MP-PM-06).
class SubjectProfileScreen extends StatefulWidget {
  const SubjectProfileScreen({super.key});

  @override
  State<SubjectProfileScreen> createState() => _SubjectProfileScreenState();
}

class _SubjectProfileScreenState extends State<SubjectProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _tagController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final current = context.read<AppStateProvider>().settings;
    _nameController = TextEditingController(text: current.subjectName);
    _tagController = TextEditingController(text: current.subjectTag);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  Future<void> _submitForm() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    final provider = context.read<AppStateProvider>();
    final sanitizedName = Validators.sanitize(_nameController.text);
    final sanitizedTag = Validators.sanitize(_tagController.text);

    await provider.updateSettings(
      provider.settings.copyWith(
        subjectName: sanitizedName,
        subjectTag: sanitizedTag,
      ),
    );
    AppLogger.info('SubjectProfile', 'Updated subject profile');

    if (!mounted) return;
    setState(() => _isSaving = false);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.panelDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: const BorderSide(color: AppTheme.greenAccent, width: 2),
        ),
        title: const Text(
          'PROFILE SAVED',
          style: TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
            color: AppTheme.greenAccent,
          ),
        ),
        content: Text(
          'Subject: $sanitizedName\nLab Tag: $sanitizedTag',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            color: AppTheme.textPrimary,
          ),
        ),
        actions: [
          PixelButton(
            label: 'OK',
            compact: true,
            accentColor: AppTheme.greenAccent,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'LAB SUBJECT PROFILE',
          style: TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: PixelPanel(
                borderColor: AppTheme.cyanAccent,
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.science_outlined,
                        size: 56,
                        color: AppTheme.cyanAccent,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'IDENTIFY TEST CREATURE',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Stored locally in SharedPreferences (non-sensitive label only).',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: AppTheme.textMuted,
                        ),
                      ),
                      const SizedBox(height: 18),
                      CustomTextField(
                        controller: _nameController,
                        label: 'Subject Name',
                        hint: 'e.g. Subject-01',
                        prefixIcon: Icons.badge_outlined,
                        maxLength: 20,
                        validator: Validators.validateSubjectName,
                      ),
                      CustomTextField(
                        controller: _tagController,
                        label: 'Lab Tag',
                        hint: 'e.g. LAB-A',
                        prefixIcon: Icons.tag,
                        maxLength: 10,
                        validator: Validators.validateSubjectTag,
                      ),
                      const SizedBox(height: 16),
                      PixelButton(
                        label: _isSaving ? 'SAVING...' : 'SAVE PROFILE',
                        icon: Icons.save,
                        accentColor: AppTheme.greenAccent,
                        filled: true,
                        onPressed: _isSaving ? null : _submitForm,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
