import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/crypto/identity_service.dart';
import '../l10n/app_localizations.dart';
import '../providers/mesh_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/reduced_motion.dart';
import 'legal_screen.dart';

// ---------------------------------------------------------------------------
// 온보딩 화면
// ---------------------------------------------------------------------------

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  // 페이지 2: 닉네임
  final _nicknameController = TextEditingController();
  final _nicknameFocusNode = FocusNode();
  bool _nicknameError = false;

  // 페이지 3: 약관 동의
  bool _agreeTerms = false;
  bool _agreePrivacy = false;
  bool _agreeGuidelines = false;

  bool _completing = false;

  @override
  void dispose() {
    _pageController.dispose();
    _nicknameController.dispose();
    _nicknameFocusNode.dispose();
    super.dispose();
  }

  // ── 페이지 이동 ───────────────────────────────────────────────────────────

  void _nextPage() {
    if (_currentPage == 1) {
      // 닉네임 유효성 검사
      final nickname = _nicknameController.text.trim();
      if (nickname.isEmpty) {
        setState(() => _nicknameError = true);
        return;
      }
      setState(() => _nicknameError = false);
      FocusScope.of(context).unfocus();
    }

    if (_currentPage < 2) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  void _prevPage() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  // ── 온보딩 완료 ───────────────────────────────────────────────────────────

  Future<void> _complete() async {
    if (!_agreeTerms || !_agreePrivacy || !_agreeGuidelines) return;

    final nickname = _nicknameController.text.trim();
    final l = AppLocalizations.of(context)!;

    setState(() => _completing = true);
    try {
      // 닉네임 저장
      await IdentityService.instance.setNickname(
        nickname.isNotEmpty ? nickname : l.defaultNickname,
      );
      ref.read(myNicknameProvider.notifier).state =
          IdentityService.instance.myNickname;

      // 온보딩 완료 플래그 저장
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('onboarding_complete', true);

      // 프로바이더 상태 업데이트 → _AppShell이 다음 화면으로 전환
      ref.read(onboardingCompleteProvider.notifier).markComplete();
    } catch (_) {
      // SharedPreferences I/O 실패 등 저장 실패 시 사용자에게 피드백.
      // 이 catch 가 없으면 버튼 스피너만 멈추고 온보딩이 묵묵히 안 넘어가
      // 사용자가 원인을 전혀 알 수 없었다.
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l.saveFailed),
          duration: const Duration(seconds: 3),
        ),
      );
    } finally {
      if (mounted) setState(() => _completing = false);
    }
  }

  // ── 법률 화면 이동 ────────────────────────────────────────────────────────

  void _openLegal(String type) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LegalScreen(type: type)),
    );
  }

  // ── 빌드 ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l = AppLocalizations.of(context)!;

    return PopScope(
      // 2~3페이지에서 시스템 백 버튼은 이전 페이지로 이동(입력·동의 보존).
      // 1페이지에서는 정상 pop 을 허용해 백이 앱 종료로 이어지도록 한다.
      canPop: _currentPage == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _completing) return;
        if (_currentPage > 0) _prevPage();
      },
      child: Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // ── 도트 인디케이터 ────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.only(top: JSpacing.xl, bottom: JSpacing.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(3, (i) {
                  final active = i == _currentPage;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: JSpacing.xs),
                    width: active ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: active
                          ? colors.primary
                          : colors.primary.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(JRadius.xs),
                    ),
                  );
                }),
              ),
            ),

            // ── 페이지 뷰 ──────────────────────────────────────────────────
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _currentPage = i),
                children: [
                  _Page1Intro(colors: colors, theme: theme),
                  _Page2Nickname(
                    controller: _nicknameController,
                    focusNode: _nicknameFocusNode,
                    hasError: _nicknameError,
                    colors: colors,
                    theme: theme,
                  ),
                  _Page3Consent(
                    agreeTerms: _agreeTerms,
                    agreePrivacy: _agreePrivacy,
                    agreeGuidelines: _agreeGuidelines,
                    onTermsChanged: (v) =>
                        setState(() => _agreeTerms = v ?? false),
                    onPrivacyChanged: (v) =>
                        setState(() => _agreePrivacy = v ?? false),
                    onGuidelinesChanged: (v) =>
                        setState(() => _agreeGuidelines = v ?? false),
                    onOpenLegal: _openLegal,
                    colors: colors,
                    theme: theme,
                  ),
                ],
              ),
            ),

            // ── 하단 버튼 ──────────────────────────────────────────────────
            Padding(
              padding:
                  const EdgeInsets.fromLTRB(JSpacing.xxl, JSpacing.sm, JSpacing.xxl, JSpacing.xxl),
              child: Row(
                children: [
                  // 뒤로 버튼 (1페이지에서는 숨김)
                  if (_currentPage > 0)
                    Padding(
                      padding: const EdgeInsets.only(right: JSpacing.md),
                      child: OutlinedButton(
                        onPressed: _completing ? null : _prevPage,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: JSpacing.xl,
                            vertical: JSpacing.lg,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(JRadius.md),
                          ),
                        ),
                        child: Text(l.prev),
                      ),
                    ),

                  Expanded(
                    child: FilledButton(
                      onPressed: _completing
                          ? null
                          : (_currentPage < 2
                              ? _nextPage
                              : (_agreeTerms &&
                                      _agreePrivacy &&
                                      _agreeGuidelines
                                  ? _complete
                                  : null)),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: JSpacing.lg),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(JRadius.md),
                        ),
                      ),
                      child: _completing
                          ? SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: colors.onPrimary,
                              ),
                            )
                          : Text(
                              _currentPage < 2 ? l.next : l.start,
                              style: JTextStyle.titleMedium,
                            ),
                    ),
                  ),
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

// ---------------------------------------------------------------------------
// 페이지 1: 앱 소개
// ---------------------------------------------------------------------------

class _Page1Intro extends StatelessWidget {
  final ColorScheme colors;
  final ThemeData theme;

  const _Page1Intro({required this.colors, required this.theme});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return LayoutBuilder(builder: (context, constraints) {
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: JSpacing.xxxl),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // 브랜드 로고 — 그라디언트 배경 + 메시 아이콘 레이어
              _BrandLogo(colors: colors)
                  .animateUnlessReduced(
                    context,
                    onPlay: (c) => c.repeat(reverse: true),
                  )
                  .shimmer(
                    duration: 2400.ms,
                    color: colors.primary.withValues(alpha: 0.15),
                  ),
              const SizedBox(height: JSpacing.xxxl),

              // 앱 이름
              Text(
                l.appTitle,
                style: JTextStyle.displayLarge.copyWith(
                  color: colors.primary,
                ),
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 100.ms)
                  .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 100.ms),
              const SizedBox(height: JSpacing.lg),

              // 메인 슬로건
              Text(
                l.appTagline,
                style: JTextStyle.titleMedium,
                textAlign: TextAlign.center,
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 200.ms)
                  .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 200.ms),
              const SizedBox(height: JSpacing.xxl),

              // 특징 목록 — 스태거드 진입
              _FeatureItem(
                icon: Icons.wifi_off,
                title: l.onboardingFeatureNoInternetTitle,
                description: l.onboardingFeatureNoInternetDesc,
                accentColor: colors.primary,
                colors: colors,
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 300.ms)
                  .slideY(begin: 0.12, end: 0, duration: 400.ms, delay: 300.ms),
              const SizedBox(height: JSpacing.md),
              _FeatureItem(
                icon: Icons.lock_outline,
                title: l.onboardingFeatureE2ETitle,
                description: l.onboardingFeatureE2EDesc,
                accentColor: JColors.connected,
                colors: colors,
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 400.ms)
                  .slideY(begin: 0.12, end: 0, duration: 400.ms, delay: 400.ms),
              const SizedBox(height: JSpacing.md),
              _FeatureItem(
                icon: Icons.hub_outlined,
                title: l.onboardingFeatureMeshTitle,
                description: l.onboardingFeatureMeshDesc,
                accentColor: JColors.searching,
                colors: colors,
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 500.ms)
                  .slideY(begin: 0.12, end: 0, duration: 400.ms, delay: 500.ms),
            ],
          ),
        ),
      );
    });
  }
}

// 브랜드 로고 위젯 — 그라디언트 배경 + 메시 아이콘 컴포지트
class _BrandLogo extends StatelessWidget {
  final ColorScheme colors;

  const _BrandLogo({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            kSeedColor,
            colors.primary,
          ],
        ),
        borderRadius: BorderRadius.circular(JRadius.xl),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 배경 블루투스 — 흐릿하게 배치해 깊이감 표현
          Icon(
            Icons.bluetooth,
            size: 72,
            color: colors.onPrimary.withValues(alpha: 0.15),
          ),
          // 전경 메시 네트워크 아이콘
          Icon(
            Icons.cell_tower,
            size: 52,
            color: colors.onPrimary,
          ),
        ],
      ),
    )
        .animateUnlessReduced(context)
        .fadeIn(duration: 500.ms)
        .scale(begin: const Offset(0.8, 0.8), end: const Offset(1, 1), duration: 500.ms, curve: Curves.easeOutBack);
  }
}

class _FeatureItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final Color accentColor;
  final ColorScheme colors;

  const _FeatureItem({
    required this.icon,
    required this.title,
    required this.description,
    required this.accentColor,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(JRadius.md),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 왼쪽 카테고리 색상 강조 스트립 (4px)
            Container(
              width: 4,
              color: accentColor,
            ),
            const SizedBox(width: JSpacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: JSpacing.sm,
                vertical: JSpacing.md,
              ),
              child: Icon(icon, color: accentColor, size: JIconSize.lg),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: JSpacing.sm,
                  vertical: JSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: JTextStyle.bodyMediumSemibold,
                    ),
                    Text(
                      description,
                      style: JTextStyle.caption.copyWith(
                        color: colors.onSurface.withValues(alpha: JOpacity.secondary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 페이지 2: 닉네임 설정
// ---------------------------------------------------------------------------

class _Page2Nickname extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool hasError;
  final ColorScheme colors;
  final ThemeData theme;

  const _Page2Nickname({
    required this.controller,
    required this.focusNode,
    required this.hasError,
    required this.colors,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return LayoutBuilder(builder: (context, constraints) {
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: JSpacing.xxxl),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.person_outline,
                    size: 44,
                    color: colors.onSecondaryContainer,
                  ),
                ),
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms)
                  .scale(
                    begin: const Offset(0.8, 0.8),
                    end: const Offset(1, 1),
                    duration: 400.ms,
                    curve: Curves.easeOutBack,
                  ),
              const SizedBox(height: JSpacing.xxxl),

              Text(
                l.onboardingSetNicknameTitle,
                style: JTextStyle.displayMedium,
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 100.ms)
                  .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 100.ms),
              const SizedBox(height: JSpacing.sm),
              Text(
                l.onboardingSetNicknameDesc,
                style: JTextStyle.bodyMedium.copyWith(
                  color: colors.onSurface.withValues(alpha: JOpacity.secondary),
                ),
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 200.ms)
                  .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 200.ms),
              const SizedBox(height: JSpacing.xxxl),

              TextField(
                controller: controller,
                focusNode: focusNode,
                maxLength: 20,
                decoration: InputDecoration(
                  labelText: l.nicknameLabel,
                  hintText: l.nicknameExampleHint,
                  errorText: hasError ? l.nicknameEmpty : null,
                  prefixIcon: const Icon(Icons.person_outline),
                  counterText: '',
                ),
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 300.ms)
                  .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 300.ms),
              const SizedBox(height: JSpacing.sm),
              Text(
                l.nicknameMaxLengthHint,
                style: JTextStyle.caption.copyWith(
                  color: colors.onSurface.withValues(alpha: JOpacity.hint),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

// ---------------------------------------------------------------------------
// 페이지 3: 약관 동의
// ---------------------------------------------------------------------------

class _Page3Consent extends StatelessWidget {
  final bool agreeTerms;
  final bool agreePrivacy;
  final bool agreeGuidelines;
  final ValueChanged<bool?> onTermsChanged;
  final ValueChanged<bool?> onPrivacyChanged;
  final ValueChanged<bool?> onGuidelinesChanged;
  final void Function(String type) onOpenLegal;
  final ColorScheme colors;
  final ThemeData theme;

  const _Page3Consent({
    required this.agreeTerms,
    required this.agreePrivacy,
    required this.agreeGuidelines,
    required this.onTermsChanged,
    required this.onPrivacyChanged,
    required this.onGuidelinesChanged,
    required this.onOpenLegal,
    required this.colors,
    required this.theme,
  });

  bool get _allAgreed => agreeTerms && agreePrivacy && agreeGuidelines;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return LayoutBuilder(builder: (context, constraints) {
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: JSpacing.xxl),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: colors.tertiaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.handshake_outlined,
                    size: 44,
                    color: colors.onTertiaryContainer,
                  ),
                ),
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms)
                  .scale(
                    begin: const Offset(0.8, 0.8),
                    end: const Offset(1, 1),
                    duration: 400.ms,
                    curve: Curves.easeOutBack,
                  ),
              const SizedBox(height: JSpacing.xxxl),

              Text(
                l.onboardingTermsTitle,
                style: JTextStyle.displayMedium,
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 100.ms)
                  .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 100.ms),
              const SizedBox(height: JSpacing.sm),
              Text(
                l.onboardingTermsDesc,
                style: JTextStyle.bodyMedium.copyWith(
                  color: colors.onSurface.withValues(alpha: JOpacity.secondary),
                ),
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 200.ms)
                  .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 200.ms),
              const SizedBox(height: JSpacing.xxl),

              // 전체 동의
              // Material, not a colored Container: ListTile paints its ink on
              // the nearest Material, so a DecoratedBox in between hid the
              // splash and tripped a ListTile assertion in debug builds.
              Material(
                color: _allAgreed
                    ? colors.primaryContainer
                    : colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(JRadius.md),
                child: CheckboxListTile(
                  title: Text(
                    l.agreeAll,
                    style: JTextStyle.titleMedium.copyWith(fontWeight: FontWeight.bold),
                  ),
                  value: _allAgreed,
                  tristate: false,
                  onChanged: (v) {
                    final agreed = v ?? false;
                    onTermsChanged(agreed);
                    onPrivacyChanged(agreed);
                    onGuidelinesChanged(agreed);
                  },
                  controlAffinity: ListTileControlAffinity.leading,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(JRadius.md),
                  ),
                ),
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 300.ms)
                  .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 300.ms),
              const SizedBox(height: JSpacing.sm),

              // 개별 약관 — 스태거드 진입
              _ConsentItem(
                title: l.agreeTerms,
                agreed: agreeTerms,
                onChanged: onTermsChanged,
                onViewTap: () => onOpenLegal('terms'),
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 380.ms)
                  .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 380.ms),
              const SizedBox(height: JSpacing.xs),
              _ConsentItem(
                title: l.agreePrivacy,
                agreed: agreePrivacy,
                onChanged: onPrivacyChanged,
                onViewTap: () => onOpenLegal('privacy'),
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 460.ms)
                  .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 460.ms),
              const SizedBox(height: JSpacing.xs),
              _ConsentItem(
                title: l.agreeGuidelines,
                agreed: agreeGuidelines,
                onChanged: onGuidelinesChanged,
                onViewTap: () => onOpenLegal('guidelines'),
              )
                  .animateUnlessReduced(context)
                  .fadeIn(duration: 400.ms, delay: 540.ms)
                  .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 540.ms),

              if (!_allAgreed) ...[
                const SizedBox(height: JSpacing.lg),
                Text(
                  l.mustAgreeAll,
                  style: JTextStyle.caption.copyWith(
                    color: colors.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    });
  }
}

class _ConsentItem extends StatelessWidget {
  final String title;
  final bool agreed;
  final ValueChanged<bool?> onChanged;
  final VoidCallback onViewTap;

  const _ConsentItem({
    required this.title,
    required this.agreed,
    required this.onChanged,
    required this.onViewTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    return Material(
      color: colors.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(JRadius.sm),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          // The whole label toggles the checkbox, and MergeSemantics gives the
          // checkbox its label; previously screen readers announced an
          // unlabeled checkbox and only the 40dp box itself was tappable.
          // "View" stays a separate button.
          Expanded(
            child: MergeSemantics(
              child: InkWell(
                onTap: () => onChanged(!agreed),
                child: Row(
                  children: [
                    Checkbox(
                      value: agreed,
                      onChanged: onChanged,
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: JSpacing.md,
                        ),
                        child: Text(
                          title,
                          style: JTextStyle.bodyMedium,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          TextButton(
            onPressed: onViewTap,
            child: Text(
              l.view,
              style: JTextStyle.caption.copyWith(
                color: colors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
