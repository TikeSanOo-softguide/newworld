import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/storage/secure_storage.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_dialog.dart';
import '../auth/auth_service.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  String _account = '';
  String? _displayName;
  String _balance = '0';
  bool _loggingOut = false;
  bool _openingBettingReport = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final storage = ref.read(secureStorageProvider);
    final account = await storage.getAccount() ?? '';
    final displayName = await storage.getDisplayName();
    final balance = await storage.getBalance();
    if (!mounted) return;
    setState(() {
      _account = account;
      _displayName = displayName;
      _balance = balance;
    });
  }

  Future<void> _showCustomerServiceUnavailable() async {
    await showGoldDialog(
      context: context,
      kind: GoldDialogKind.info,
      title: '在线客服',
      message: '在线客服暂不可用，请稍后再试。',
    );
  }

  Future<void> _showUsdtInfo() {
    return showDialog<void>(
      context: context,
      builder: (context) => const _UsdtInfoDialog(),
    );
  }

  Future<void> _logout() async {
    final accepted = await showGoldDialog(
      context: context,
      kind: GoldDialogKind.confirm,
      title: '提示',
      message: '确定要注销登录吗？',
      cancelLabel: '取消',
    );
    if (!accepted || !mounted || _loggingOut) return;
    setState(() => _loggingOut = true);
    await ref.read(authServiceProvider).logout();
    if (!mounted) return;
    context.go(AppRoutes.login);
  }

  void _returnToLobby() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.lobby);
    }
  }

  Future<void> _openBettingReport() async {
    if (_openingBettingReport) return;
    setState(() => _openingBettingReport = true);
    try {
      await context.push(AppRoutes.bettingReport);
    } finally {
      if (mounted) setState(() => _openingBettingReport = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.white,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.black,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Theme(
        data: Theme.of(context).copyWith(
          brightness: Brightness.light,
          scaffoldBackgroundColor: Colors.white,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF168FD3),
            brightness: Brightness.light,
          ),
        ),
        child: Scaffold(
          backgroundColor: Colors.white,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final pageWidth = constraints.maxWidth.clamp(0.0, 1100.0);
                final profileHeight = (pageWidth * 0.35).clamp(132.0, 158.0);
                final cellHeight = (pageWidth / 3 * 0.52).clamp(64.0, 88.0);
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: profileHeight,
                          child: _buildMemberSummary(pageWidth),
                        ),
                        Table(
                          border: TableBorder.all(
                            color: const Color(0xFFB7B7B7),
                            width: 0.6,
                          ),
                          children: [
                            TableRow(
                              children: [
                                _SettingsMenuTile(
                                  key: const ValueKey(
                                    'settings-change-password',
                                  ),
                                  icon: _buildPasswordMenuIcon(),
                                  label: '修改密码',
                                  onTap: () => context.push(
                                    AppRoutes.settingsChangePassword,
                                  ),
                                  height: cellHeight,
                                ),
                                _SettingsMenuTile(
                                  key: const ValueKey(
                                    'settings-customer-service',
                                  ),
                                  icon: _buildCustomerServiceMenuIcon(),
                                  label: '在线客服',
                                  onTap: _showCustomerServiceUnavailable,
                                  height: cellHeight,
                                ),
                                _SettingsMenuTile(
                                  key: const ValueKey('settings-usdt-info'),
                                  icon: const Icon(
                                    Icons.currency_exchange_rounded,
                                    size: 40,
                                    color: Color(0xFF168FD3),
                                  ),
                                  label: 'USDT说明',
                                  onTap: _showUsdtInfo,
                                  height: cellHeight,
                                ),
                              ],
                            ),
                            TableRow(
                              children: [
                                _SettingsMenuTile(
                                  key: const ValueKey('settings-logout'),
                                  icon: const Icon(
                                    Icons.logout_rounded,
                                    size: 40,
                                    color: Color(0xFF168FD3),
                                  ),
                                  label: '注销登录',
                                  onTap: _loggingOut ? null : _logout,
                                  loading: _loggingOut,
                                  height: cellHeight,
                                ),
                                _SettingsMenuTile(
                                  key: const ValueKey(
                                    'settings-betting-report',
                                  ),
                                  icon: const Icon(
                                    Icons.receipt_long_rounded,
                                    size: 40,
                                    color: Color(0xFF168FD3),
                                  ),
                                  label: '下注记录',
                                  onTap: _openingBettingReport
                                      ? null
                                      : _openBettingReport,
                                  loading: _openingBettingReport,
                                  height: cellHeight,
                                ),
                                SizedBox(height: cellHeight),
                              ],
                            ),
                            TableRow(
                              children: List.generate(
                                3,
                                (_) => SizedBox(height: cellHeight),
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Table(
                          border: TableBorder.all(
                            color: const Color(0xFFB7B7B7),
                            width: 0.6,
                          ),
                          children: [
                            TableRow(
                              children: List.generate(
                                3,
                                (_) => SizedBox(height: cellHeight + 14),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 42),
                        Center(
                          child: SizedBox(
                            width: (pageWidth * 0.73).clamp(0.0, 760.0),
                            height: 42,
                            child: _LobbyButton(onPressed: _returnToLobby),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMemberSummary(double pageWidth) {
    final displayName = _displayName?.trim();
    final title = displayName == null || displayName.isEmpty
        ? (_account.isEmpty ? '会员' : _account)
        : displayName;
    final logoSize = (pageWidth * 0.21).clamp(78.0, 96.0);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: pageWidth * 0.045),
      child: Row(
        children: [
          Image.asset(
            AppAssets.logo,
            width: logoSize,
            height: logoSize,
            errorBuilder: (context, error, stackTrace) => const Icon(
              Icons.account_circle_outlined,
              color: Color(0xFF168FD3),
              size: 72,
            ),
          ),
          SizedBox(width: pageWidth * 0.035),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '昵称:$title',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _profileTextStyle,
                ),
                const SizedBox(height: 5),
                Text(
                  '账号:$_account',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _profileTextStyle,
                ),
                const SizedBox(height: 5),
                Text(
                  '余额:$_balance',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _profileTextStyle,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const _profileTextStyle = TextStyle(
    color: Colors.black,
    fontSize: 18,
    height: 1.25,
  );

  Widget _buildPasswordMenuIcon() {
    return const SizedBox(
      width: 40,
      height: 40,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.currency_yen_rounded, size: 37, color: Color(0xFF168FD3)),
          Positioned(
            right: 0,
            bottom: 0,
            child: Icon(
              Icons.lock_outline_rounded,
              size: 17,
              color: Color(0xFF168FD3),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerServiceMenuIcon() {
    return const SizedBox(
      width: 40,
      height: 40,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.groups_rounded, size: 35, color: Color(0xFF168FD3)),
          SizedBox(height: 1),
          SizedBox(
            width: 28,
            height: 3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0xFFBFA344),
                borderRadius: BorderRadius.all(Radius.circular(3)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsMenuTile extends StatelessWidget {
  const _SettingsMenuTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.height,
    this.loading = false,
  });

  final Widget icon;
  final String label;
  final VoidCallback? onTap;
  final double height;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Material(
        color: Colors.white,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (loading)
                const SizedBox(
                  width: 40,
                  height: 40,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF168FD3),
                  ),
                )
              else
                icon,
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.black, fontSize: 15),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LobbyButton extends StatelessWidget {
  const _LobbyButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF286E1B),
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w400),
      ),
      child: const Text('返回大厅'),
    );
  }
}

class _UsdtInfoDialog extends StatelessWidget {
  const _UsdtInfoDialog();

  static const _information =
      '本公司支持 USDT (泰达币) 支付，USDT 支付隐密，安全，快捷。用户无需姓名或银行卡号即可完成交易。1USDT (泰达币) 约等于1美元。 USDT 不受任何银行监管，用户可放心存放在bitpie (比特派) 或其他数字钱包里。 用户可通过数字货币交易平台 (如欧易平台，币安平台等)，购买USDT，也可通过地下U商进行购买或与本公司购买，与本公司进行支付，兑换成人民币进行游戏。也可开设U币游戏结算的账户 安卓手机需要翻墙用国外网络下载，网站：bitpie.com 软件名：bitpie (比特派) 钱包，苹果手机需要更换国外ID才能下载。';

  static const _warning = '***注意钱包有12个英文单词是备份助记词，不能拍照，不能抓图，不能忘记，最好手动登记***';

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 600, maxHeight: height * 0.82),
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0x99C6A15B)),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xF2302416), Color(0xF614100C), Color(0xFA0C0A08)],
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'USDT说明',
                style: TextStyle(
                  color: CasinoColors.gold,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      const Text(
                        _information,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFFF4E7C3),
                          fontSize: 14,
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        _warning,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: CasinoColors.gold,
                          fontSize: 14,
                          height: 1.6,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              GoldButton(label: '确定', onPressed: () => Navigator.pop(context)),
            ],
          ),
        ),
      ),
    );
  }
}
