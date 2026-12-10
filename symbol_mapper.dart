import '../models/crt_models.dart';
import 'meta_api_service.dart';

class SymbolMapper {
  final MetaApiService _api;
  SymbolMapper(this._api);

  static const Map<String, List<String>> _aliases = {
    'XAUUSD': ['XAUUSD', 'GOLD', 'XAUUSDm', 'XAUUSDc', 'XAUUSD.pro', 'XAUUSD#', 'XAU/USD'],
    'XAGUSD': ['XAGUSD', 'SILVER', 'XAGUSDm', 'XAGUSDc', 'XAGUSD.pro', 'XAGUSD#', 'XAG/USD'],
    'USDJPY': ['USDJPY', 'USDJPYm', 'USDJPYc', 'USDJPY.pro', 'USDJPY#', 'USD/JPY'],
    'GBPUSD': ['GBPUSD', 'GBPUSDm', 'GBPUSDc', 'GBPUSD.pro', 'GBPUSD#', 'GBP/USD'],
  };

  Future<Map<String, SymbolSpec>> mapCoreSymbols(String token, String accountId) async {
    final marketWatch = await _api.getMarketWatchSymbols(token, accountId);
    final mapped = <String, SymbolSpec>{};

    for (final entry in _aliases.entries) {
      final canonical = entry.key;
      final match = _findBestMatch(marketWatch, entry.value, canonical);
      if (match == null) continue;

      final spec = await _api.getSymbolSpecification(token, accountId, match);
      mapped[canonical] = SymbolSpec(
        canonicalName: canonical,
        brokerSymbol: match,
        contractSize: (spec['contractSize'] as num?)?.toDouble() ?? (canonical == 'XAUUSD' ? 100.0 : 100000.0),
        tickSize: (spec['tickSize'] as num?)?.toDouble() ?? 0.01,
        tickValue: (spec['tickValue'] as num?)?.toDouble() ?? 1.0,
        digits: (spec['digits'] as num?)?.toInt() ?? 2,
        minLot: (spec['minVolume'] as num?)?.toDouble() ?? 0.01,
        lotStep: (spec['volumeStep'] as num?)?.toDouble() ?? 0.01,
      );
    }
    return mapped;
  }

  String? _findBestMatch(List<String> marketWatch, List<String> candidates, String canonical) {
    for (final alias in candidates) {
      for (final s in marketWatch) {
        if (s.toUpperCase() == alias.toUpperCase()) return s;
      }
    }
    final kw = canonical == 'XAUUSD' ? 'GOLD' : canonical == 'XAGUSD' ? 'SILVER' : canonical;
    for (final s in marketWatch) {
      final u = s.toUpperCase();
      if (u.startsWith(canonical) || u.contains(kw)) return s;
    }
    return null;
  }
}
