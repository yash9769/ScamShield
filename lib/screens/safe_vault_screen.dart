import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../services/localization_service.dart';
import '../services/vault_lock_service.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import 'vault_lock_screens.dart';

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

/// The Safe Vault. Shut behind a PIN (4 or 6 digits) and, if the person wants,
/// fingerprint or face unlock, like a bank app. It locks again when the app is
/// left and after a few idle minutes.
class SafeVaultScreen extends StatefulWidget {
  const SafeVaultScreen({super.key, this.lockService});

  /// Replaced in tests.
  final VaultLockService? lockService;

  @override
  State<SafeVaultScreen> createState() => _SafeVaultScreenState();
}

enum _Gate { loading, error, setup, locked, open }

class _SafeVaultScreenState extends State<SafeVaultScreen>
    with WidgetsBindingObserver {
  late final VaultLockService _lock = widget.lockService ?? VaultLockService();
  _Gate _gate = _Gate.loading;
  int _pinLen = 4;
  BiometricKind _bioKind = BiometricKind.none;
  bool _bioOn = false;
  Timer? _idle;
  bool _changingPin = false;

  static const _idleLimit = Duration(minutes: 3);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setSecure(true);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _idle?.cancel();
    _setSecure(false);
    super.dispose();
  }

  static const _securityChannel = MethodChannel(
    'com.example.scamshield/security',
  );

  /// Blocks screenshots and the recent-apps preview while the vault screen is
  /// open (Android FLAG_SECURE). Best effort: where the platform has no such
  /// call (tests, other platforms), nothing happens.
  Future<void> _setSecure(bool on) async {
    try {
      await _securityChannel.invokeMethod('setSecure', {'on': on});
    } catch (_) {}
  }

  Future<void> _start() async {
    if (_gate != _Gate.loading) setState(() => _gate = _Gate.loading);
    int? len;
    BiometricKind kind;
    bool on;
    try {
      len = await _lock.pinLength;
      kind = await _lock.availability();
      on = len != null && kind != BiometricKind.none
          ? await _lock.biometricEnabled
          : false;
    } catch (e) {
      debugPrint('Safe Vault lock could not be read: $e');
      if (mounted) setState(() => _gate = _Gate.error);
      return;
    }
    if (!mounted) return;
    setState(() {
      _pinLen = len ?? 4;
      _bioKind = kind;
      _bioOn = on;
      _gate = len == null ? _Gate.setup : _Gate.locked;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Leaving the app shuts the vault. Not `inactive`: the fingerprint prompt
    // itself briefly makes the app inactive.
    if (state == AppLifecycleState.paused && _gate == _Gate.open) _lockNow();
  }

  void _lockNow() {
    _idle?.cancel();
    if (!mounted) return;
    setState(() => _gate = _Gate.locked);
  }

  void _opened() {
    _bumpIdle();
    setState(() {
      _gate = _Gate.open;
      _changingPin = false;
    });
  }

  void _bumpIdle() {
    _idle?.cancel();
    _idle = Timer(_idleLimit, () {
      if (_gate == _Gate.open) _lockNow();
    });
  }

  Future<void> _afterSetup() async {
    final len = await _lock.pinLength;
    final on = await _lock.biometricEnabled;
    if (!mounted) return;
    setState(() {
      _pinLen = len ?? 4;
      _bioOn = on;
    });
    _opened();
  }

  /// Wipes the vault and the lock, after the person chose to.
  Future<void> _resetEverything() async {
    try {
      await const FlutterSecureStorage().delete(key: _vaultKeyForReset);
    } catch (_) {}
    await _lock.reset();
    if (!mounted) return;
    setState(() {
      _bioOn = false;
      _gate = _Gate.setup;
    });
  }

  Future<void> _setBiometric(bool on) async {
    if (on) {
      final ok = await _lock.enableBiometric(_t('vault_unlock_bio'));
      if (!mounted) return;
      setState(() => _bioOn = ok);
    } else {
      await _lock.disableBiometric();
      if (!mounted) return;
      setState(() => _bioOn = false);
    }
  }

  static String _t(String key) => LocalizationService.tr(key);

  @override
  Widget build(BuildContext context) {
    switch (_gate) {
      case _Gate.loading:
        return Scaffold(
          appBar: AppBar(title: Text(_t('vault_title'))),
          body: const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          ),
        );
      case _Gate.error:
        return Scaffold(
          appBar: AppBar(title: Text(_t('vault_title'))),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 48,
                    color: AppColors.warning,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _t('vault_error'),
                    style: AppText.heading,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: _start,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(_t('tr_retry')),
                  ),
                ],
              ),
            ),
          ),
        );
      case _Gate.setup:
        return Scaffold(
          appBar: AppBar(title: Text(_t('vault_title'))),
          body: VaultSetupView(
            key: const ValueKey('setup'),
            service: _lock,
            onDone: _afterSetup,
          ),
        );
      case _Gate.locked:
        return Scaffold(
          appBar: AppBar(title: Text(_t('vault_title'))),
          body: VaultUnlockView(
            key: UniqueKey(),
            service: _lock,
            length: _pinLen,
            biometric: _bioOn ? _bioKind : BiometricKind.none,
            onUnlocked: _opened,
            onReset: _resetEverything,
          ),
        );
      case _Gate.open:
        if (_changingPin) {
          return Scaffold(
            appBar: AppBar(
              title: Text(_t('vault_change_pin')),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _changingPin = false),
              ),
            ),
            body: VaultSetupView(
              key: const ValueKey('change'),
              service: _lock,
              onDone: _afterSetup,
            ),
          );
        }
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _bumpIdle(),
          child: _VaultContents(
            lock: _lock,
            pinLength: _pinLen,
            bioKind2: _bioOn ? _bioKind : BiometricKind.none,
            onReset: _resetEverything,
            onLock: _lockNow,
            onChangePin: () => setState(() => _changingPin = true),
            bioKind: _bioKind,
            bioOn: _bioOn,
            onBioChanged: _setBiometric,
          ),
        );
    }
  }
}

/// How long after opening (or the last re-check) a secret can be shown or
/// copied without asking for the PIN again.
@visibleForTesting
Duration vaultRecheckGrace = const Duration(seconds: 60);

const _vaultKeyForReset = 'scamshield_vault_notes';

class _VaultContents extends StatefulWidget {
  const _VaultContents({
    required this.lock,
    required this.pinLength,
    required this.bioKind2,
    required this.onReset,
    required this.onLock,
    required this.onChangePin,
    required this.bioKind,
    required this.bioOn,
    required this.onBioChanged,
  });

  final VaultLockService lock;
  final int pinLength;

  /// Biometric kind to offer when re-checking, none if it is turned off.
  final BiometricKind bioKind2;
  final Future<void> Function() onReset;
  final VoidCallback onLock;
  final VoidCallback onChangePin;
  final BiometricKind bioKind;
  final bool bioOn;
  final ValueChanged<bool> onBioChanged;

  @override
  State<_VaultContents> createState() => _VaultContentsState();
}

class _VaultContentsState extends State<_VaultContents> {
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

  /// Seeing or copying a secret needs the PIN (or fingerprint/face) again if
  /// the vault was opened, or last re-checked, more than a minute ago. Being
  /// inside the vault is not enough: a phone left open on a table should not
  /// give up every password to whoever picks it up.
  DateTime _lastAuth = DateTime.now();

  Future<bool> _stepUp() async {
    if (DateTime.now().difference(_lastAuth) < vaultRecheckGrace) return true;
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: Text(LocalizationService.tr('vault_recheck'))),
          body: VaultUnlockView(
            service: widget.lock,
            length: widget.pinLength,
            biometric: widget.bioKind2,
            onUnlocked: () => Navigator.of(ctx).pop(true),
            onReset: () async {
              Navigator.of(ctx).pop(false);
              await widget.onReset();
            },
          ),
        ),
      ),
    );
    if (ok == true) _lastAuth = DateTime.now();
    return ok == true;
  }

  Future<void> _toggleShowAll() async {
    if (!_showAll && !await _stepUp()) return;
    if (!mounted) return;
    setState(() => _showAll = !_showAll);
  }

  Future<void> _toggleReveal(VaultNote n) async {
    final hiding = _revealed.containsKey(n.id);
    if (!hiding && !await _stepUp()) return;
    if (!mounted) return;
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
    if (!await _stepUp()) return;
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
        title: Text(
          LocalizationService.tr('vault_title'),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
        ),
        centerTitle: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.lock_outline_rounded),
            color: AppColors.primary,
            tooltip: LocalizationService.tr('vault_lock_now'),
            onPressed: widget.onLock,
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) {
              if (v == 'pin') widget.onChangePin();
              if (v == 'bio') widget.onBioChanged(!widget.bioOn);
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'pin',
                child: Text(LocalizationService.tr('vault_change_pin')),
              ),
              if (widget.bioKind != BiometricKind.none)
                PopupMenuItem(
                  value: 'bio',
                  child: Text(
                    widget.bioOn
                        ? LocalizationService.tr('vault_bio_off')
                        : LocalizationService.tr('vault_menu_bio'),
                  ),
                ),
            ],
          ),
          if (_notes.isNotEmpty)
            IconButton(
              icon: Icon(
                _showAll ? Icons.visibility : Icons.visibility_off,
                color: AppColors.primary,
              ),
              onPressed: _toggleShowAll,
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
