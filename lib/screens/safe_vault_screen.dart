import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../theme.dart';
import '../widgets/motion.dart';

class VaultNote {
  final String id;
  final String title;
  final String content;
  final String category;
  final DateTime createdAt;

  VaultNote({
    required this.id,
    required this.title,
    required this.content,
    required this.category,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'content': content,
    'category': category,
    'createdAt': createdAt.toIso8601String(),
  };

  factory VaultNote.fromJson(Map<String, dynamic> json) => VaultNote(
    id: json['id'],
    title: json['title'],
    content: json['content'],
    category: json['category'] ?? 'General',
    createdAt: DateTime.parse(json['createdAt']),
  );
}

class SafeVaultScreen extends StatefulWidget {
  const SafeVaultScreen({super.key});

  @override
  State<SafeVaultScreen> createState() => _SafeVaultScreenState();
}

class _SafeVaultScreenState extends State<SafeVaultScreen> {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _vaultKey = 'scamshield_vault_notes';
  static const _categories = [
    'Passwords',
    'Bank PIN',
    'Recovery Keys',
    'Private Note',
  ];

  /// How long a revealed secret stays on screen, and how long a copied one
  /// stays on the clipboard.
  static const _revealFor = Duration(seconds: 20);
  static const _clipboardFor = Duration(seconds: 30);

  List<VaultNote> _notes = [];
  bool _isLoading = true;

  /// True when the stored vault could not be read. The list is then empty only
  /// because it did not load, so adding an item would overwrite what is really
  /// stored. Nothing can be added until a retry succeeds.
  bool _loadFailed = false;

  bool _showAll = false;
  final Map<String, Timer> _revealed = {};
  Timer? _clipboardTimer;

  /// Saves run one after another, so two quick changes cannot write out of
  /// order and leave the older list on disk.
  Future<bool> _saveChain = Future.value(true);

  @override
  void initState() {
    super.initState();
    _loadNotes();
  }

  @override
  void dispose() {
    for (final t in _revealed.values) {
      t.cancel();
    }
    // The clipboard timer is left to finish: leaving the screen should not
    // leave a copied password on the clipboard.
    super.dispose();
  }

  Future<void> _loadNotes() async {
    setState(() {
      _isLoading = true;
      _loadFailed = false;
    });
    try {
      final raw = await _storage.read(key: _vaultKey);
      if (raw != null && raw.isNotEmpty) {
        final List<dynamic> decoded = json.decode(raw);
        _notes = decoded.map((e) => VaultNote.fromJson(e)).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      }
    } catch (e) {
      debugPrint('Safe Vault load error: $e');
      _loadFailed = true;
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<bool> _saveNotes() {
    final snapshot = json.encode(_notes.map((n) => n.toJson()).toList());
    _saveChain = _saveChain.then((_) async {
      try {
        await _storage.write(key: _vaultKey, value: snapshot);
        return true;
      } catch (e) {
        debugPrint('Safe Vault save error: $e');
        return false;
      }
    });
    return _saveChain.then((ok) {
      if (!ok) _toast('Could not save to this phone\'s secure storage.');
      return ok;
    });
  }

  void _toast(String message, {SnackBarAction? action, Duration? duration}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: action,
          duration: duration ?? const Duration(seconds: 4),
        ),
      );
  }

  // ── Reveal and copy ───────────────────────────────────────────────────────

  bool _isShown(VaultNote n) => _showAll || _revealed.containsKey(n.id);

  void _toggleReveal(VaultNote n) {
    setState(() {
      final t = _revealed.remove(n.id);
      if (t != null) {
        t.cancel();
      } else {
        _revealed[n.id] = Timer(_revealFor, () {
          if (!mounted) return;
          setState(() => _revealed.remove(n.id));
        });
      }
    });
  }

  Future<void> _copy(VaultNote n) async {
    await Clipboard.setData(ClipboardData(text: n.content));
    _clipboardTimer?.cancel();
    _clipboardTimer = Timer(_clipboardFor, () async {
      // Only clear what this vault put there: if the person has since copied
      // something else, leave it alone.
      final now = await Clipboard.getData(Clipboard.kTextPlain);
      if (now?.text == n.content) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    });
    _toast(
      'Copied. It clears from the clipboard in ${_clipboardFor.inSeconds} seconds.',
    );
  }

  // ── Add and edit ──────────────────────────────────────────────────────────

  Future<void> _editNote([VaultNote? existing]) async {
    final titleController = TextEditingController(text: existing?.title);
    final contentController = TextEditingController(text: existing?.content);
    String category = existing?.category ?? 'Passwords';
    String? titleError;

    final result = await showDialog<VaultNote>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            existing == null ? 'Add to your vault' : 'Edit this item',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Name',
                    hintText: 'e.g. Bank card PIN',
                    errorText: titleError,
                  ),
                  onChanged: (_) {
                    if (titleError != null) {
                      setDialogState(() => titleError = null);
                    }
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  // Lets the label shrink to the dialog's width; without it
                  // "Recovery Keys" plus the arrow overflowed on 360 px phones.
                  isExpanded: true,
                  dropdownColor: AppColors.surface,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: [
                    for (final c in _categories)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) => setDialogState(() => category = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: contentController,
                  maxLines: 3,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'The secret',
                    hintText: 'Kept on this phone only',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Cancel',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                final title = titleController.text.trim();
                if (title.isEmpty) {
                  setDialogState(() => titleError = 'Give it a name');
                  return;
                }
                Navigator.pop(
                  ctx,
                  VaultNote(
                    id:
                        existing?.id ??
                        DateTime.now().microsecondsSinceEpoch.toString(),
                    title: title,
                    content: contentController.text.trim(),
                    category: category,
                    createdAt: existing?.createdAt ?? DateTime.now(),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
              ),
              child: const Text(
                'Save',
                style: TextStyle(
                  color: AppColors.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    // The controllers are not disposed here: the dialog is still animating
    // closed and rebuilds with them, which throws if they are already gone.
    if (result == null) return;

    final before = List<VaultNote>.from(_notes);
    setState(() {
      final i = _notes.indexWhere((n) => n.id == result.id);
      if (i == -1) {
        _notes.insert(0, result);
      } else {
        _notes[i] = result;
      }
    });
    final ok = await _saveNotes();
    if (!ok && mounted) setState(() => _notes = before);
    if (ok) {
      _toast(existing == null ? 'Saved to your vault.' : 'Changes saved.');
    }
  }

  // ── Delete, with undo ─────────────────────────────────────────────────────

  Future<void> _deleteNote(VaultNote note) async {
    final index = _notes.indexWhere((n) => n.id == note.id);
    if (index == -1) return;
    setState(() {
      _notes.removeAt(index);
      _revealed.remove(note.id)?.cancel();
    });
    final ok = await _saveNotes();
    if (!ok) {
      if (mounted) setState(() => _notes.insert(index, note));
      return;
    }
    _toast(
      'Deleted "${note.title}".',
      duration: const Duration(seconds: 6),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () async {
          if (_notes.any((n) => n.id == note.id)) return;
          setState(() => _notes.insert(index.clamp(0, _notes.length), note));
          await _saveNotes();
        },
      ),
    );
  }

  Future<void> _deleteAllNotes() async {
    if (_notes.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Delete everything in the vault?',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'This deletes all ${_notes.length} items for good. This cannot be '
          'undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text(
              'Delete all',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final backup = List<VaultNote>.from(_notes);
    setState(() {
      _notes.clear();
      _revealed.clear();
    });
    final ok = await _saveNotes();
    if (!ok && mounted) setState(() => _notes = backup);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Safe Vault',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
        ),
        centerTitle: false,
        actions: [
          if (_notes.isNotEmpty)
            IconButton(
              icon: Icon(
                _showAll ? Icons.visibility : Icons.visibility_off,
                color: AppColors.primary,
              ),
              onPressed: () => setState(() => _showAll = !_showAll),
              tooltip: _showAll ? 'Hide all' : 'Show all',
            ),
          if (_notes.isNotEmpty)
            IconButton(
              icon: const Icon(
                Icons.delete_sweep_outlined,
                color: AppColors.danger,
              ),
              onPressed: _deleteAllNotes,
              tooltip: 'Delete everything',
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          _buildVaultBanner(),
          Expanded(child: _buildVaultBody()),
        ],
      ),
      floatingActionButton: (_isLoading || _loadFailed)
          ? null
          : FloatingActionButton.extended(
              onPressed: _editNote,
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Add to vault',
                style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0),
              ),
            ),
    );
  }

  Widget _buildVaultBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.surfaceLight),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_rounded, color: AppColors.primary, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Kept on this phone, in its secure storage. It is never sent '
              'anywhere.',
              style: AppText.secondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVaultBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_loadFailed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: AppColors.warning,
              ),
              const SizedBox(height: 16),
              Text(
                'The vault could not be opened',
                style: AppText.heading,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Your items are still stored. Nothing has been changed. Try '
                'again; if it keeps failing, restart the app.',
                textAlign: TextAlign.center,
                style: AppText.bodyMuted,
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _loadNotes,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    if (_notes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.lock_outline_rounded,
                size: 54,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: 20),
              Text('Your vault is empty', style: AppText.heading),
              const SizedBox(height: 8),
              Text(
                'Keep PINs, passwords and recovery codes here instead of in '
                'your messages or notes. Tap "Add to vault" to start.',
                textAlign: TextAlign.center,
                style: AppText.bodyMuted,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: _notes.length,
      itemBuilder: (ctx, i) {
        final note = _notes[i];
        final shown = _isShown(note);
        return Reveal(
          delay: Reveal.step(i, stepMs: 45),
          offsetY: 16,
          child: Dismissible(
            key: Key('note_${note.id}'),
            direction: DismissDirection.endToStart,
            // No "are you sure": it is undoable, which is kinder than a
            // dialog every time.
            onDismissed: (_) => _deleteNote(note),
            background: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.only(right: 20),
              alignment: Alignment.centerRight,
              decoration: BoxDecoration(
                color: AppColors.danger,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(Icons.delete, color: Colors.white),
            ),
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.surfaceLight),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _editNote(note),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              note.title,
                              style: AppText.subheading,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryWash,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              note.category,
                              style: AppText.caption.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              shown
                                  ? (note.content.isEmpty
                                        ? '(nothing saved)'
                                        : note.content)
                                  : '••••••••••••',
                              style: TextStyle(
                                fontSize: 15,
                                fontFamily: shown ? 'monospace' : null,
                                color: shown
                                    ? AppColors.textPrimary
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: shown ? 'Hide' : 'Show',
                            icon: Icon(
                              shown ? Icons.visibility_off : Icons.visibility,
                              color: AppColors.primary,
                              size: 22,
                            ),
                            onPressed: () => _toggleReveal(note),
                          ),
                          IconButton(
                            tooltip: 'Copy',
                            icon: const Icon(
                              Icons.copy,
                              color: AppColors.primary,
                              size: 20,
                            ),
                            onPressed: () => _copy(note),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
