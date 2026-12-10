enum PlatformType { mt4, mt5 }

enum TradingMode { scalping, dayTrading, swingTrading }

enum LotMode { fixed, autoRisk }

enum TpMode { usdTarget, crtOpposite }

enum CrtDirection { bullish, bearish }

class KenyanBrokerPresets {
  static const List<String> servers = [
    'ExnessKE-MT5Trial1',
    'ExnessKE-MT5Real1',
    'HFMarketsKE-Demo2',
    'HFMarketsKE-Live2',
    'PepperstoneKE-MT5-Demo01',
    'PepperstoneKE-MT5-Live01',
    'EGMSecurities-Demo',
    'EGMSecurities-Live',
    'XMGlobal-MT5',
  ];
}

class BrokerCredentials {
  final PlatformType platform;
  final String serverName;
  final String accountNumber;
  final String password;
  final String metaApiToken;
  final String? metaApiAccountId;

  const BrokerCredentials({
    required this.platform,
    required this.serverName,
    required this.accountNumber,
    required this.password,
    required this.metaApiToken,
    this.metaApiAccountId,
  });

  String get platformString => platform == PlatformType.mt4 ? 'mt4' : 'mt5';
}

class SymbolSpec {
  final String canonicalName;
  final String brokerSymbol;
  final double contractSize;
  final double tickSize;
  final double tickValue;
  final int digits;
  final double minLot;
  final double lotStep;

  const SymbolSpec({
    required this.canonicalName,
    required this.brokerSymbol,
    required this.contractSize,
    required this.tickSize,
    required this.tickValue,
    required this.digits,
    this.minLot = 0.01,
    this.lotStep = 0.01,
  });
}

class Candle {
  final DateTime time;
  final double open;
  final double high;
  final double low;
  final double close;

  const Candle({
    required this.time,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
  });

  factory Candle.fromMetaApiJson(Map<String, dynamic> json) {
    return Candle(
      time: DateTime.parse(json['time'] as String).toUtc(),
      open: (json['open'] as num).toDouble(),
      high: (json['high'] as num).toDouble(),
      low: (json['low'] as num).toDouble(),
      close: (json['close'] as num).toDouble(),
    );
  }
}

class CrtSignal {
  final String canonicalSymbol;
  final String brokerSymbol;
  final CrtDirection direction;
  final double crh;
  final double crl;
  final double entryPrice;
  final double rawSweepExtreme;
  final DateTime candle3Time;

  const CrtSignal({
    required this.canonicalSymbol,
    required this.brokerSymbol,
    required this.direction,
    required this.crh,
    required this.crl,
    required this.entryPrice,
    required this.rawSweepExtreme,
    required this.candle3Time,
  });
}

class BotConfig {
  final TradingMode mode;
  final LotMode lotMode;
  final double fixedLot;
  final double riskPercent;
  final double maxSlUsd;
  final TpMode tpMode;
  final double tpUsd;
  final double spreadBufferTicks;
  final double trailingActivationTicks;
  final double trailingStepTicks;
  final bool londonKillzone;
  final bool newYorkKillzone;

  const BotConfig({
    this.mode = TradingMode.dayTrading,
    this.lotMode = LotMode.fixed,
    this.fixedLot = 0.01,
    this.riskPercent = 1.0,
    this.maxSlUsd = 10.0,
    this.tpMode = TpMode.usdTarget,
    this.tpUsd = 20.0,
    this.spreadBufferTicks = 15.0,
    this.trailingActivationTicks = 150.0,
    this.trailingStepTicks = 50.0,
    this.londonKillzone = true,
    this.newYorkKillzone = true,
  });

  String get crtTimeframe {
    switch (mode) {
      case TradingMode.scalping:
        return '15m';
      case TradingMode.dayTrading:
        return '1h';
      case TradingMode.swingTrading:
        return '1d';
    }
  }

  BotConfig copyWith({
    TradingMode? mode,
    LotMode? lotMode,
    double? fixedLot,
    double? riskPercent,
    double? maxSlUsd,
    TpMode? tpMode,
    double? tpUsd,
    double? spreadBufferTicks,
    double? trailingActivationTicks,
    double? trailingStepTicks,
    bool? londonKillzone,
    bool? newYorkKillzone,
  }) {
    return BotConfig(
      mode: mode ?? this.mode,
      lotMode: lotMode ?? this.lotMode,
      fixedLot: fixedLot ?? this.fixedLot,
      riskPercent: riskPercent ?? this.riskPercent,
      maxSlUsd: maxSlUsd ?? this.maxSlUsd,
      tpMode: tpMode ?? this.tpMode,
      tpUsd: tpUsd ?? this.tpUsd,
      spreadBufferTicks: spreadBufferTicks ?? this.spreadBufferTicks,
      trailingActivationTicks: trailingActivationTicks ?? this.trailingActivationTicks,
      trailingStepTicks: trailingStepTicks ?? this.trailingStepTicks,
      londonKillzone: londonKillzone ?? this.londonKillzone,
      newYorkKillzone: newYorkKillzone ?? this.newYorkKillzone,
    );
  }
}
