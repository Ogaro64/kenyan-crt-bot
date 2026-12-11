import 'dart:math';
import '../models/crt_models.dart';

class CrtEngine {
 CrtSignal? evaluate3CandleCrt({
 required List<Candle> candles,
 required SymbolSpec spec,
 }) {
 if (candles.length < 3) return null;
 final c1 = candles[candles.length - 3];
 final c2 = candles[candles.length - 2];
 final c3 = candles[candles.length - 1];

 final crh = c1.high;
 final crl = c1.low;

 // Skip ambiguous outside bars that sweep both CRH and CRL
 if (c2.high > crh && c2.low < crl) return null;

 if (c2.high > crh && c2.close <= crh && c2.close >= crl) {
 return CrtSignal(
 canonicalSymbol: spec.canonicalName,
 brokerSymbol: spec.brokerSymbol,
 direction: CrtDirection.bearish,
 crh: crh,
 crl: crl,
 entryPrice: c3.open,
 rawSweepExtreme: c2.high,
 candle3Time: c3.time,
 );
 }

 if (c2.low < crl && c2.close >= crl && c2.close <= crh) {
 return CrtSignal(
 canonicalSymbol: spec.canonicalName,
 brokerSymbol: spec.brokerSymbol,
 direction: CrtDirection.bullish,
 crh: crh,
 crl: crl,
 entryPrice: c3.open,
 rawSweepExtreme: c2.low,
 candle3Time: c3.time,
 );
 }
 return null;
 }

 bool isInsideKillzone(DateTime utcNow, BotConfig config) {
 if (!config.londonKillzone && !config.newYorkKillzone) return true;
 final h = utcNow.hour;
 final inLondon = config.londonKillzone && h >= 7 && h < 11;
 final inNy = config.newYorkKillzone && h >= 12 && h < 16;
 return inLondon || inNy;
 }

 double resolveLotSize({
 required double accountBalance,
 required double slDistance,
 required SymbolSpec spec,
 required BotConfig config,
 }) {
 if (config.lotMode == LotMode.fixed) {
 return max(spec.minLot, config.fixedLot);
 }
 final riskAmt = accountBalance * (config.riskPercent / 100.0);
 if (slDistance <= 0 || spec.tickSize <= 0 || spec.tickValue <= 0) return spec.minLot;
 final ticks = slDistance / spec.tickSize;
 final lossPerLot = ticks * spec.tickValue;
 if (lossPerLot <= 0) return spec.minLot;
 final raw = riskAmt / lossPerLot;
 final stepped = ((raw / spec.lotStep) + 1e-9).floor() * spec.lotStep;
 // Cap at the broker max, re-floored to a valid lot step so the order
 // is never rejected for exceeding max volume.
 final maxStepped = (spec.maxLot / spec.lotStep).floor() * spec.lotStep;
 final capped = stepped > maxStepped ? maxStepped : stepped;
 return max(spec.minLot, double.parse(capped.toStringAsFixed(_lotDecimals(spec.lotStep))));
 }

 /// Decimals needed to express a lotStep exactly (0.01 -> 2, 0.001 -> 3).
 /// The old code hard-coded 2, which breaks brokers with a 0.001 step.
 int _lotDecimals(double step) {
 final s = step.toString();
 if (s.contains('e') || s.contains('E')) return 4;
 final parts = s.split('.');
 return parts.length == 2 ? parts[1].length : 0;
 }

 double computeCappedStopLoss({
 required CrtDirection direction,
 required double entryPrice,
 required double rawSweepExtreme,
 required double lots,
 required SymbolSpec spec,
 required BotConfig config,
 }) {
 final buffer = config.spreadBufferTicks * spec.tickSize;
 final wickDist = (direction == CrtDirection.bullish
 ? (entryPrice - (rawSweepExtreme - buffer))
 : ((rawSweepExtreme + buffer) - entryPrice))
 .abs();

 double maxUsdDist = wickDist;
 if (config.maxSlUsd > 0 && lots > 0 && spec.tickValue > 0 && spec.tickSize > 0) {
 final maxTicks = config.maxSlUsd / (lots * spec.tickValue);
 maxUsdDist = maxTicks * spec.tickSize;
 }

 final finalDist = min(wickDist, maxUsdDist);
 final rawSl = direction == CrtDirection.bullish ? entryPrice - finalDist : entryPrice + finalDist;
 return _roundDigits(rawSl, spec.digits);
 }

 double computeTakeProfit({
 required CrtDirection direction,
 required double entryPrice,
 required double crh,
 required double crl,
 required double lots,
 required SymbolSpec spec,
 required BotConfig config,
 }) {
 if (config.tpMode == TpMode.crtOpposite) {
 return _roundDigits(direction == CrtDirection.bullish ? crh : crl, spec.digits);
 }
 final ticks = config.tpUsd / max(0.0001, lots * spec.tickValue);
 final dist = ticks * spec.tickSize;
 final rawTp = direction == CrtDirection.bullish ? entryPrice + dist : entryPrice - dist;
 return _roundDigits(rawTp, spec.digits);
 }

 double? computeTrailingStop({
 required CrtDirection direction,
 required double currentPrice,
 required double currentSl,
 required double entryPrice,
 required SymbolSpec spec,
 required BotConfig config,
 }) {
 final activationDist = config.trailingActivationTicks * spec.tickSize;
 final stepDist = config.trailingStepTicks * spec.tickSize;

 if (direction == CrtDirection.bullish) {
 if (currentPrice - entryPrice < activationDist) return null;
 if (currentSl < entryPrice) return _roundDigits(entryPrice, spec.digits);
 final candidate = _roundDigits(currentPrice - stepDist, spec.digits);
 if (candidate > currentSl) return candidate;
 } else {
 if (entryPrice - currentPrice < activationDist) return null;
 if (currentSl == 0 || currentSl > entryPrice) return _roundDigits(entryPrice, spec.digits);
 final candidate = _roundDigits(currentPrice + stepDist, spec.digits);
 if (candidate < currentSl) return candidate;
 }
 return null;
 }

 double _roundDigits(double val, int digits) {
 final f = pow(10, digits).toDouble();
 return (val * f).round() / f;
 }
}
