import 'package:flutter/material.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../services/breach_service.dart';
import '../services/breach_watch_service.dart';

class BreachScreen extends StatefulWidget {
  final int initialIndex;

  const BreachScreen({super.key, this.initialIndex = 0});

  @override
  State<BreachScreen> createState() => _BreachScreenState();
}

class _BreachScreenState extends State<BreachScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  List<BreachInfo> _breaches = [];
  bool _isLoading = true;
  String _error = '';

  BreachStats? _stats;

  final TextEditingController _emailController = TextEditingController();
  BreachCheckResult? _emailResult;
  bool _isCheckingEmail = false;
  String _emailError = '';
  String _checkedEmail = '';
  String _checkStatus = 'idle';
  bool _isWatched = false;
  bool _togglingWatch = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialIndex.clamp(0, 1),
    );
    _loadBreaches();
    _loadStats();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _loadBreaches() async {
    setState(() {
      _isLoading = true;
      _error = '';
    });
    try {
      final breaches = await BreachService.getRecentBreaches(limit: 30);
      if (mounted) {
        setState(() {
          _breaches = breaches;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Failed to fetch breach feed. Check connection.';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadStats() async {
    try {
      final stats = await BreachService.getBreachStats();
      if (mounted) setState(() => _stats = stats);
    } catch (_) {
      // Stats are non-critical; the hero simply shows placeholders on failure.
    }
  }

  Future<void> _checkEmail() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _emailError = 'Please enter a valid email address.';
        _checkStatus = 'invalid_input';
      });
      return;
    }

    setState(() {
      _isCheckingEmail = true;
      _emailError = '';
      _emailResult = null;
      _checkedEmail = email;
      _checkStatus = 'loading';
    });

    try {
      final result = await BreachService.checkEmailBreach(email);
      final watched = await BreachWatchService.isWatched(email);
      if (mounted) {
        setState(() {
          _isCheckingEmail = false;
          _emailResult = result;
          _isWatched = watched;
          _checkStatus = result.exposed
              ? 'success_exposed'
              : 'success_no_exposure';
        });
      }
    } on BreachCheckException catch (e) {
      if (mounted) {
        setState(() {
          _isCheckingEmail = false;
          _checkStatus = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isCheckingEmail = false;
          _checkStatus = 'api_error';
        });
      }
    }
  }

  /// A ready-made result for a demo: no typing, no network. It is labelled as
  /// an example in the result so nobody mistakes it for a real lookup.
  void _showExample({required bool exposed}) {
    final email = exposed ? 'example.exposed@email.com' : 'example.safe@email.com';
    _emailController.text = email;
    final result = BreachCheckResult(
      email: email,
      exposed: exposed,
      breachCount: exposed ? 3 : 0,
      breaches: exposed
          ? const [
              BackendBreachInfo(
                name: 'Adobe',
                domain: 'adobe.com',
                date: '2013-10-04',
                dataClasses: ['Email addresses', 'Password hints', 'Passwords'],
              ),
              BackendBreachInfo(
                name: 'LinkedIn',
                domain: 'linkedin.com',
                date: '2012-05-05',
                dataClasses: ['Email addresses', 'Passwords'],
              ),
              BackendBreachInfo(
                name: 'Canva',
                domain: 'canva.com',
                date: '2019-05-24',
                dataClasses: ['Email addresses', 'Names', 'Passwords'],
              ),
            ]
          : const [],
      source: 'Example (not a real lookup)',
      checkedAt: DateTime.now().toUtc().toIso8601String(),
    );
    setState(() {
      _isCheckingEmail = false;
      _emailError = '';
      _checkedEmail = email;
      _emailResult = result;
      _isWatched = false;
      _checkStatus = exposed ? 'success_exposed' : 'success_no_exposure';
    });
  }

  String _formatCheckedAt(String? checkedAt) {
    if (checkedAt == null || checkedAt.length < 10) return 'recent';
    return checkedAt.substring(0, 10);
  }

  Future<void> _toggleWatch() async {
    final result = _emailResult;
    if (result == null || _togglingWatch) return;

    setState(() => _togglingWatch = true);

    String message;
    if (_isWatched) {
      await BreachWatchService.unwatch(_checkedEmail);
      message = 'Stopped watching $_checkedEmail.';
      if (mounted) setState(() => _isWatched = false);
    } else {
      // Seed with the count we just measured, so the existing exposures are
      // the baseline and only genuinely new ones raise an alert later.
      final added = await BreachWatchService.watch(
        _checkedEmail,
        result.breachCount,
      );
      message = added
          ? 'Watching $_checkedEmail. We\'ll re-check when you open the app.'
          : 'You can watch up to ${BreachWatchService.maxWatched} addresses. Remove one first.';
      if (mounted) setState(() => _isWatched = added);
    }

    if (!mounted) return;
    setState(() => _togglingWatch = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.textPrimary,
      ),
    );
  }

  Widget _buildWatchToggle() {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isWatched
              ? AppColors.primary.withValues(alpha: 0.5)
              : AppColors.surfaceLight.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        children: [
          Icon(
            _isWatched ? Icons.notifications_active : Icons.notifications_none,
            color: _isWatched ? AppColors.primary : AppColors.textSecondary,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isWatched ? 'Watching this address' : 'Watch this address',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _isWatched
                      ? 'You\'ll be alerted if it turns up in a new breach.'
                      : 'A breach check only reflects today. Watch it and we\'ll re-check on app open.',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _togglingWatch
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                )
              : Switch(value: _isWatched, onChanged: (_) => _toggleWatch()),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Data breaches'),
        centerTitle: false,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
          tabs: const [
            Tab(
              icon: Icon(Icons.mark_email_read_outlined),
              text: 'Email Breach Check',
            ),
            Tab(icon: Icon(Icons.public_outlined), text: 'Recent Breaches'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildEmailCheck(), _buildBreachList()],
      ),
    );
  }

  Widget _buildBreachList() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }
    if (_error.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.wifi_off,
                color: AppColors.textSecondary,
                size: 48,
              ),
              const SizedBox(height: 16),
              Text(
                _error,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadBreaches,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                ),
                child: const Text(
                  'Retry Feed',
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
    }

    return RefreshIndicator(
      onRefresh: _loadBreaches,
      color: AppColors.primary,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _breaches.length + 1,
        itemBuilder: (ctx, i) {
          if (i == 0) return _buildBreachHeader();
          return Reveal(
            delay: Reveal.step(i, stepMs: 45, baseMs: 0),
            offsetY: 16,
            child: _buildBreachCard(_breaches[i - 1]),
          );
        },
      ),
    );
  }

  Widget _buildBreachHeader() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.danger.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: AppColors.danger,
              size: 32,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_breaches.length} Global Security Incidents',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Live feed of verified security breaches and leaked databases.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Helper to get severity color and text
  // Format date from breach timestamp
  String _formatBreachDate(String? date) {
    if (date == null || date.isEmpty) return 'Unknown date';
    try {
      final dateTime = DateTime.parse(date);
      return '${dateTime.day}/${dateTime.month}/${dateTime.year}';
    } catch (_) {
      return date;
    }
  }

  Widget _buildBreachCard(BreachInfo breach) {
    final isVerified = breach.isVerified;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isVerified
              ? AppColors.surfaceLight.withValues(alpha: 0.5)
              : AppColors.warning.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(
                  'https://www.google.com/s2/favicons?domain=${breach.domain}&sz=32',
                  width: 32,
                  height: 32,
                  errorBuilder: (_, _, _) => Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.security,
                      color: AppColors.danger,
                      size: 18,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (isVerified)
                          const Icon(
                            Icons.verified,
                            color: AppColors.primary,
                            size: 14,
                          ),
                        if (isVerified) const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            breach.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      breach.domain,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      'Breach date: ${_formatBreachDate(breach.breachDate)}',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: (isVerified ? AppColors.danger : AppColors.warning)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      isVerified ? 'Verified' : 'Unverified',
                      style: TextStyle(
                        color: isVerified
                            ? AppColors.danger
                            : AppColors.warning,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${(breach.pwnCount / 1000).toStringAsFixed(0)}K leaked',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            breach.description,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          if (!isVerified)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: AppColors.warning,
                    size: 14,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Unverified report',
                    style: TextStyle(
                      color: AppColors.warning,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmailCheck() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Reveal(delay: Reveal.step(0), child: _buildScaleHero()),
          const SizedBox(height: 20),
          Reveal(
            delay: Reveal.step(1),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppColors.surfaceLight.withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Check an email address',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textSecondary,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'user@example.com',
                      prefixIcon: Icon(
                        Icons.email_outlined,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  if (_emailError.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      _emailError,
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontSize: 13,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton.icon(
                      onPressed: _isCheckingEmail ? null : _checkEmail,
                      icon: _isCheckingEmail
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.onPrimary,
                              ),
                            )
                          : const Icon(Icons.search, color: AppColors.onPrimary),
                      label: Text(
                        _isCheckingEmail ? 'Checking…' : 'Check email',
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _isCheckingEmail
                            ? null
                            : () => _showExample(exposed: true),
                        icon: const Icon(Icons.warning_amber_rounded, size: 18),
                        label: const Text('Exposed example'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          side: BorderSide(
                            color: AppColors.danger.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _isCheckingEmail
                            ? null
                            : () => _showExample(exposed: false),
                        icon: const Icon(Icons.verified_outlined, size: 18),
                        label: const Text('Safe example'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.success,
                          side: BorderSide(
                            color: AppColors.success.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (_checkStatus != 'idle') Reveal(child: _buildEmailResultWidget()),
          // Only offer the standing watch once a check actually succeeded —
          // there's no baseline count to seed it with otherwise.
          if (_emailResult != null &&
              (_checkStatus == 'success_exposed' ||
                  _checkStatus == 'success_no_exposure'))
            Reveal(child: _buildWatchToggle()),
          const SizedBox(height: 24),
          Reveal(delay: Reveal.step(2), child: _buildWhatToDoSection()),
        ],
      ),
    );
  }

  /// The scale numbers, Apple-Health style: one neutral card, numbers doing
  /// the talking. These were four tiles with red, blue, purple and green icon
  /// discs under a gradient headline, which spent the verdict colours on
  /// decoration.
  Widget _buildScaleHero() {
    final stats = _stats;
    String v(int? n) => n == null ? '—' : BreachStats.format(n);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('The scale of the problem', style: AppText.heading),
          const SizedBox(height: 6),
          Text(
            'Real records exposed in real breaches. Are yours among them?',
            style: AppText.secondary,
          ),
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(
                child: _buildStatCard(
                  Icons.shield_outlined,
                  stats == null ? '—' : '${stats.totalBreaches}',
                  'Data breaches',
                ),
              ),
              Expanded(
                child: _buildStatCard(
                  Icons.storage_rounded,
                  v(stats?.exposedRecords),
                  'Exposed records',
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(
                child: _buildStatCard(
                  Icons.alternate_email_rounded,
                  v(stats?.exposedEmails),
                  'Exposed emails',
                ),
              ),
              Expanded(
                child: _buildStatCard(
                  Icons.key_outlined,
                  v(stats?.exposedPasswords),
                  'Exposed passwords',
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          Text(
            "The question isn't if you've been breached. It's how many times.",
            style: AppText.secondary.copyWith(color: AppColors.textPrimary),
          ),
          if (stats != null && stats.latestBreachDate.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Latest breach added ${stats.latestBreachDatePretty}',
              style: AppText.caption,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatCard(IconData icon, String value, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.textSecondary, size: 18),
        const SizedBox(height: AppSpacing.sm),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: AppText.display.copyWith(fontSize: 30)),
        ),
        const SizedBox(height: 2),
        Text(label, style: AppText.secondary),
      ],
    );
  }

  Widget _buildWhatToDoSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.surfaceLight.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: AppColors.surfaceLight,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.admin_panel_settings_rounded,
              color: AppColors.textPrimary,
              size: 28,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'What should you do?',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          Reveal(
            delay: Reveal.step(0, baseMs: 100),
            offsetY: 14,
            child: _buildRecommendationCard(
              Icons.shield_rounded,
              AppColors.warning,
              'High priority',
              'Enable Two-Factor Authentication',
              'Add 2FA on all supported accounts using an authenticator app like Google Authenticator or Authy.',
            ),
          ),
          const SizedBox(height: 12),
          Reveal(
            delay: Reveal.step(1, baseMs: 100),
            offsetY: 14,
            child: _buildRecommendationCard(
              Icons.phone_in_talk_rounded,
              AppColors.primary,
              'Recommended',
              'Watch for Phishing Calls & SMS',
              'Be cautious of unexpected calls or texts asking for personal information.',
            ),
          ),
          const SizedBox(height: 12),
          Reveal(
            delay: Reveal.step(2, baseMs: 100),
            offsetY: 14,
            child: _buildRecommendationCard(
              Icons.mark_email_unread_rounded,
              AppColors.primary,
              'Recommended',
              'Beware of Scam Mail',
              'Be skeptical of unexpected correspondence requesting personal details.',
            ),
          ),
          const SizedBox(height: 12),
          Reveal(
            delay: Reveal.step(3, baseMs: 100),
            offsetY: 14,
            child: _buildRecommendationCard(
              Icons.visibility_rounded,
              AppColors.primary,
              'Recommended',
              'Monitor Your Accounts',
              'Set up login alerts and review account activity regularly for suspicious access.',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendationCard(
    IconData icon,
    Color accent,
    String badge,
    String title,
    String description,
  ) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: accent, width: 4)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: accent, size: 20),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    color: accent,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            description,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmailResultWidget() {
    if (_checkStatus == 'loading') {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (_checkStatus == 'invalid_input') {
      return const SizedBox.shrink(); // Handled by email field error state
    }

    if (_checkStatus == 'api_error' ||
        _checkStatus == 'timeout' ||
        _checkStatus == 'rate_limit') {
      String errMsg = 'The exposure database could not be reached.';
      if (_checkStatus == 'timeout') {
        errMsg = 'The connection to the exposure database timed out.';
      } else if (_checkStatus == 'rate_limit') {
        errMsg = 'Too many requests. Please try again in a few minutes.';
      }
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.danger.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
        ),
        child: Column(
          children: [
            const Icon(Icons.error_outline, color: AppColors.danger, size: 36),
            const SizedBox(height: 10),
            const Text(
              'Exposure Check Failed',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.danger,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$errMsg\nYour security status has NOT been verified. Do not assume your credentials are safe.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _checkEmail,
              icon: const Icon(Icons.refresh, size: 16, color: AppColors.onPrimary),
              label: const Text(
                'Check again',
                style: TextStyle(
                  color: AppColors.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
              ),
            ),
          ],
        ),
      );
    }

    if (_checkStatus == 'success_no_exposure') {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.success.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  color: AppColors.success,
                  size: 28,
                ),
                SizedBox(width: 10),
                Text(
                  'Not found in any known breach',
                  style: TextStyle(
                    color: AppColors.success,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'We couldn\'t find "$_checkedEmail" in the breach databases checked by ScamShield.',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Last checked: ${_formatCheckedAt(_emailResult?.checkedAt)}',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 8),
            const Divider(color: AppColors.success, thickness: 0.5),
            const SizedBox(height: 6),
            const Text(
              'Disclaimer: "No known exposure" indicates the email was not found in database leaks indexed by our database. This does not guarantee that your account has never been compromised in private or unindexed incidents.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                fontStyle: FontStyle.italic,
                height: 1.4,
              ),
            ),
          ],
        ),
      );
    }

    if (_checkStatus == 'success_exposed') {
      final breaches = _emailResult?.breaches ?? [];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppColors.danger.withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.danger,
                      size: 28,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Found in ${breaches.length} breach${breaches.length > 1 ? 'es' : ''}',
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Warning! "$_checkedEmail" was found in public data leaks. Your passwords or credentials might be compromised.',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Breaches found for $_checkedEmail',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppColors.textSecondary,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 10),
          ...breaches.map((b) => _buildBackendBreachCard(b)),
        ],
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildBackendBreachCard(BackendBreachInfo breach) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.surfaceLight.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(
                  'https://www.google.com/s2/favicons?domain=${breach.domain}&sz=32',
                  width: 32,
                  height: 32,
                  errorBuilder: (_, _, _) => Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.security,
                      color: AppColors.danger,
                      size: 18,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      breach.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      breach.domain,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  breach.date.split('-')[0],
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Exposed Information:',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppColors.textSecondary,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: breach.dataClasses
                .map(
                  (dc) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceLight.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      dc,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}
