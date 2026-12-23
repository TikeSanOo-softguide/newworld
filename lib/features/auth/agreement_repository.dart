import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/network/app_endpoints.dart';
import '../preload/lobby_preload.dart';

final agreementRepositoryProvider = Provider<AgreementRepository>((ref) {
  return AgreementRepository(ref.watch(apiClientProvider));
});

final agreementContentProvider = FutureProvider.autoDispose<AgreementContent>(
  (ref) {
    return ref.watch(agreementRepositoryProvider).fetchAgreement();
  },
  retry: (_, _) => null,
);

/// Single parsed line/clause from the backend agreement text.
class AgreementClause {
  const AgreementClause({required this.text, required this.isNumbered});

  final String text;
  final bool isNumbered;
}

/// Structured agreement payload retrieved from the backend parameter settings.
class AgreementContent {
  const AgreementContent({required this.title, required this.clauses});

  static const String defaultTitle = '协议条款';

  final String title;
  final List<AgreementClause> clauses;

  bool get isEmpty => clauses.isEmpty;

  factory AgreementContent.fromRaw({
    required String rawValue,
    String? rawTitle,
  }) {
    final resolvedTitle =
        rawTitle != null && rawTitle.trim().isNotEmpty
            ? rawTitle.trim()
            : defaultTitle;
    final numberedPattern = RegExp(r'^\d+[.、]');
    final clauses = rawValue
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .map(
          (line) => AgreementClause(
            text: line,
            isNumbered: numberedPattern.hasMatch(line),
          ),
        )
        .toList(growable: false);

    return AgreementContent(title: resolvedTitle, clauses: clauses);
  }
}

/// Fetches member agreement content from the backend public settings API.
class AgreementRepository {
  AgreementRepository(this._api);

  final ApiClient _api;

  Future<AgreementContent> fetchAgreement() async {
    final json = await _api.getJson(
      AppEndpoints.publicSettings,
      diagnosticLabel: 'agreement_settings',
    );
    final settings = extractNamedList(json, 'parameterSettings');
    for (final item in settings) {
      if (item['type']?.toString() == 'agreement') {
        final rawValue = item['value']?.toString() ?? '';
        final rawTitle = item['title']?.toString();
        return AgreementContent.fromRaw(
          rawValue: rawValue,
          rawTitle: rawTitle,
        );
      }
    }
    return const AgreementContent(
      title: AgreementContent.defaultTitle,
      clauses: [],
    );
  }
}
