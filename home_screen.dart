import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import '../models/crt_models.dart';
import '../services/crt_engine.dart';
import '../services/foreground_service.dart';
import '../services/meta_api_service.dart';
import '../services/secure_storage_service.dart';
import '../services/symbol_mapper.dart';
import 'login_screen.dart';

class HomeScreen extends StatefulWidget {
 final BrokerCredentials credentials;
 const HomeScreen({super.key, required this.credentials});

 @override
 State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
 final _api = MetaApiService();
 final _engine = CrtEngine();
 BotConfig _config = const BotConfig();
 Map<String, SymbolSpec> _mapped = {};
 List<Map<String, dynamic>> _openPositions = [];
 final Map<String, DateTime> _lastCandle3Entry = {};
 final List<String> _logs = [];

 double _balance = 0;
 double _equity = 0;
 double _floatingPnl = 0;
 bool _botRunning = false;
 bool _loading = true;
 bool _cycleRunning = false;

 final _fixedLotCtrl = TextEditingController(text: '0.01');
 final _riskPctCtrl = TextEditingController(text: '1.0');
 final _maxSlUsdCtrl = TextEditingController(text: '10.0');
 final _tpUsdCtrl = TextEditingController(text: '20.0');

 /// Null-safe access to the saved MetaApi account id. The old code
 /// force-unwrapped it (metaApiAccountId!), which crashes the app on
 /// launch if a saved login has no id.
 String? get _acctId => widget.credentials.metaApiAccountId;

 @override
 void initState() {
 super.initState();
 FlutterForegroundTask.addTaskDataCallback(_onForegroundTick);
 _bootstrap();
 }

 @override
 void dispose() {
 FlutterForegroundTask.removeTaskDataCallback(_onForegroundTick);
 _fixedLotCtrl.dispose();
 _riskPctCtrl.dispose();
 _maxSlUsdCtrl.dispose();
 _tpUsdCtrl.dispose();
 super.dispose();
 }

 void _onForegroundTick(Object data) {
 if (_botRunning) _runBotCycle();
 }

 Future<void> _bootstrap() async {
 final acctId = _acctId;
 if (acctId == null) {
 if (!mounted) return;
 setState(() => _loading = false);
 _addLog('No MetaApi account id saved. Log out and log in again to re-provision.');
 return;
 }
 try {
 final token = widget.credentials.metaApiToken;
 final info = await _api.getAccountInformation(token, acctId);
 final specs = await SymbolMapper(_api).mapCoreSymbols(token, acctId);
 final pos = await _api.getOpenPositions(token, acctId);

 if (!mounted) return;
 setState(() {
 _balance = (info['balance'] as num?)?.toDouble() ?? 0;
 _equity = (info['equity'] as num?)?.toDouble() ?? _balance;
 _floatingPnl = _equity - _balance;
 _mapped = specs;
 _openPositions = pos;
 _loading = false;
 });
 _addLog(specs.isEmpty
 ? 'Mapped 0 pairs. Ensure XAUUSD/XAGUSD/USDJPY/GBPUSD are visible in Market Watch.'
 : 'Mapped ${specs.length} pairs on ${widget.credentials.serverName}.');
 } catch (e) {
 if (!mounted) return;
 setState(() => _loading = false);
 _addLog('Init error: $e');
 }
 }

 void _addLog(String msg) {
 if (!mounted) return;
 setState(() {
 _logs.insert(0, '[${DateTime.now().toIso8601String().substring(11, 19)}] $msg');
 if (_logs.length > 60) _logs.removeLast();
 });
 }

 Future<void> _toggleBot() async {
 if (_botRunning) {
 await ForegroundServiceController.stop();
 if (!mounted) return;
 setState(() => _botRunning = false);
 _addLog('24/7 CRT Robot STOPPED.');
 } else {
 // Single driver for the trade loop: the foreground service tick
 // (every 15s). The old 20s fallback Timer ran a second, overlapping
 // loop on top of it and has been removed.
 final started = await ForegroundServiceController.requestPermissionsAndStart();
 if (!mounted) return;
 if (!started) {
 _addLog('Bot NOT started: notification permission denied. Allow notifications and try again.');
 return;
 }
 setState(() => _botRunning = true);
 _addLog('24/7 CRT Robot STARTED (${_config.mode.name}).');
 _runBotCycle();
 }
 }

 Future<void> _runBotCycle() async {
 if (!_botRunning || !mounted || _cycleRunning) return;
 final acctId = _acctId;
 if (acctId == null) {
 _addLog('Cycle skipped: no MetaApi account id saved.');
 return;
 }
 _cycleRunning = true;
 try {
 final token = widget.credentials.metaApiToken;

 try {
 final info = await _api.getAccountInformation(token, acctId);
 final positions = await _api.getOpenPositions(token, acctId);
 if (!mounted) return;
 setState(() {
 _balance = (info['balance'] as num?)?.toDouble() ?? _balance;
 _equity = (info['equity'] as num?)?.toDouble() ?? _equity;
 _floatingPnl = _equity - _balance;
 _openPositions = positions;
 });

 for (final pos in positions) {
 final sym = pos['symbol'] as String;
 final spec = _mapped.values.where((s) => s.brokerSymbol == sym).firstOrNull;
 if (spec == null) continue;
 final dir = pos['type'] == 'POSITION_TYPE_BUY' ? CrtDirection.bullish : CrtDirection.bearish;
 final newSl = _engine.computeTrailingStop(
 direction: dir,
 currentPrice: (pos['currentPrice'] as num).toDouble(),
 currentSl: (pos['stopLoss'] as num?)?.toDouble() ?? 0,
 entryPrice: (pos['openPrice'] as num).toDouble(),
 spec: spec,
 config: _config,
 );
 if (newSl != null) {
 await _api.modifyPositionSlTp(
 token: token,
 accountId: acctId,
 positionId: pos['id'] as String,
 stopLoss: newSl,
 takeProfit: (pos['takeProfit'] as num?)?.toDouble() ?? 0,
 );
 _addLog('Trailing SL moved on $sym -> $newSl');
 }
 }

 if (!_engine.isInsideKillzone(DateTime.now().toUtc(), _config)) return;

 for (final spec in _mapped.values) {
 final candles = await _api.getHistoricalCandles(token, acctId, spec.brokerSymbol, _config.crtTimeframe, limit: 5);
 final signal = _engine.evaluate3CandleCrt(candles: candles, spec: spec);
 if (signal == null) continue;

 if (_lastCandle3Entry[spec.brokerSymbol] == signal.candle3Time) continue;
 _lastCandle3Entry[spec.brokerSymbol] = signal.candle3Time;

 final fullWickDist = (signal.entryPrice - signal.rawSweepExtreme).abs() + (_config.spreadBufferTicks * spec.tickSize);
 final lots = _engine.resolveLotSize(
 accountBalance: _balance,
 slDistance: fullWickDist,
 spec: spec,
 config: _config,
 );
 final sl = _engine.computeCappedStopLoss(
 direction: signal.direction,
 entryPrice: signal.entryPrice,
 rawSweepExtreme: signal.rawSweepExtreme,
 lots: lots,
 spec: spec,
 config: _config,
 );
 final tp = _engine.computeTakeProfit(
 direction: signal.direction,
 entryPrice: signal.entryPrice,
 crh: signal.crh,
 crl: signal.crl,
 lots: lots,
 spec: spec,
 config: _config,
 );

 await _api.placeMarketOrder(
 token: token,
 accountId: acctId,
 brokerSymbol: spec.brokerSymbol,
 direction: signal.direction,
 volume: lots,
 stopLoss: sl,
 takeProfit: tp,
 );
 _addLog('ENTERED ${signal.direction.name.toUpperCase()} $lots ${spec.brokerSymbol} | SL $sl | TP $tp');
 }
 } catch (e) {
 _addLog('Cycle error: $e');
 }
 } finally {
 _cycleRunning = false;
 }
 }

 Future<void> _confirmCloseAll() async {
 final ok = await showDialog<bool>(
 context: context,
 builder: (ctx) => AlertDialog(
 title: const Text('Close All Open Trades?'),
 content: Text('This will immediately close ${_openPositions.length} open position(s) at market price.'),
 actions: [
 TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
 ElevatedButton(
 style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
 onPressed: () => Navigator.pop(ctx, true),
 child: const Text('Close All'),
 ),
 ],
 ),
 );
 if (ok != true) return;
 final token = widget.credentials.metaApiToken;
 final acctId = _acctId;
 if (acctId == null) return;
 try {
 for (final p in _openPositions) {
 await _api.closePosition(token: token, accountId: acctId, positionId: p['id'] as String);
 }
 _addLog('EMERGENCY CLOSE ALL executed.');
 _bootstrap();
 } catch (e) {
 _addLog('Close All error: $e');
 }
 }

 @override
 Widget build(BuildContext context) {
 return WithForegroundTask(
 child: Scaffold(
 appBar: AppBar(
 title: Text(widget.credentials.serverName, style: const TextStyle(fontSize: 15)),
 actions: [
 IconButton(
 icon: const Icon(Icons.logout),
 tooltip: 'Switch Broker / Disconnect',
 onPressed: () async {
 await ForegroundServiceController.stop();
 await SecureStorageService().clearCredentials();
 if (!mounted) return;
 Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
 },
 ),
 ],
 ),
 body: _loading
 ? const Center(child: CircularProgressIndicator())
 : ListView(
 padding: const EdgeInsets.all(14),
 children: [
 Card(
 child: Padding(
 padding: const EdgeInsets.all(14),
 child: Column(
 children: [
 Row(
 mainAxisAlignment: MainAxisAlignment.spaceBetween,
 children: [
 Text('Bal: \$${_balance.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold)),
 Text('Eq: \$${_equity.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold)),
 Text(
 'P/L: ${_floatingPnl >= 0 ? '+' : ''}\$${_floatingPnl.toStringAsFixed(2)}',
 style: TextStyle(
 fontWeight: FontWeight.bold,
 color: _floatingPnl >= 0 ? Colors.greenAccent : Colors.redAccent,
 ),
 ),
 ],
 ),
 const SizedBox(height: 12),
 Row(
 children: [
 Expanded(
 child: ElevatedButton(
 onPressed: _toggleBot,
 style: ElevatedButton.styleFrom(
 backgroundColor: _botRunning ? Colors.redAccent : Colors.greenAccent,
 foregroundColor: Colors.black,
 ),
 child: Text(_botRunning ? 'STOP 24/7 BOT' : 'START 24/7 BOT', style: const TextStyle(fontWeight: FontWeight.bold)),
 ),
 ),
 const SizedBox(width: 8),
 ElevatedButton(
 onPressed: _openPositions.isEmpty ? null : _confirmCloseAll,
 style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade900),
 child: const Text('Close All'),
 ),
 ],
 ),
 ],
 ),
 ),
 ),
 const SizedBox(height: 10),
 SegmentedButton<TradingMode>(
 segments: const [
 ButtonSegment(value: TradingMode.scalping, label: Text('Scalp M15')),
 ButtonSegment(value: TradingMode.dayTrading, label: Text('Day H1')),
 ButtonSegment(value: TradingMode.swingTrading, label: Text('Swing D1')),
 ],
 selected: {_config.mode},
 onSelectionChanged: (s) => setState(() {
 _config = _config.copyWith(mode: s.first);
 _lastCandle3Entry.clear();
 }),
 ),
 const SizedBox(height: 12),
 ExpansionTile(
 title: const Text('Risk, Lot Size & USD (\$) Controls', style: TextStyle(fontWeight: FontWeight.bold)),
 children: [
 SwitchListTile(
 title: const Text('Use Fixed Lot Size (off = Auto Risk %)'),
 value: _config.lotMode == LotMode.fixed,
 onChanged: (v) => setState(() => _config = _config.copyWith(lotMode: v ? LotMode.fixed : LotMode.autoRisk)),
 ),
 if (_config.lotMode == LotMode.fixed)
 TextField(
 controller: _fixedLotCtrl,
 keyboardType: TextInputType.number,
 decoration: const InputDecoration(labelText: 'Preferred Fixed Lot (e.g. 0.01, 0.05)'),
 onChanged: (v) => setState(() => _config = _config.copyWith(fixedLot: max(0.01, double.tryParse(v) ?? 0.01))),
 )
 else
 TextField(
 controller: _riskPctCtrl,
 keyboardType: TextInputType.number,
 decoration: const InputDecoration(labelText: 'Auto Risk % Per Trade'),
 onChanged: (v) => setState(() => _config = _config.copyWith(riskPercent: max(0.1, double.tryParse(v) ?? 1.0))),
 ),
 TextField(
 controller: _maxSlUsdCtrl,
 keyboardType: TextInputType.number,
 decoration: const InputDecoration(labelText: 'Max Stop Loss (\$ USD)'),
 onChanged: (v) => setState(() => _config = _config.copyWith(maxSlUsd: max(1.0, double.tryParse(v) ?? 10.0))),
 ),
 SwitchListTile(
 title: const Text('Custom Take Profit (\$ USD) (off = Opposite CRT)'),
 value: _config.tpMode == TpMode.usdTarget,
 onChanged: (v) => setState(() => _config = _config.copyWith(tpMode: v ? TpMode.usdTarget : TpMode.crtOpposite)),
 ),
 if (_config.tpMode == TpMode.usdTarget)
 TextField(
 controller: _tpUsdCtrl,
 keyboardType: TextInputType.number,
 decoration: const InputDecoration(labelText: 'Take Profit (\$ USD)'),
 onChanged: (v) => setState(() => _config = _config.copyWith(tpUsd: max(1.0, double.tryParse(v) ?? 20.0))),
 ),
 const SizedBox(height: 8),
 Text('Trailing Activation: ${_config.trailingActivationTicks.round()} ticks'),
 Slider(
 min: 20,
 max: 500,
 value: _config.trailingActivationTicks,
 onChanged: (v) => setState(() => _config = _config.copyWith(trailingActivationTicks: v)),
 ),
 Text('Trailing Step: ${_config.trailingStepTicks.round()} ticks'),
 Slider(
 min: 10,
 max: 300,
 value: _config.trailingStepTicks,
 onChanged: (v) => setState(() => _config = _config.copyWith(trailingStepTicks: v)),
 ),
 SwitchListTile(
 title: const Text('London Killzone (07:00-11:00 UTC)'),
 value: _config.londonKillzone,
 onChanged: (v) => setState(() => _config = _config.copyWith(londonKillzone: v)),
 ),
 SwitchListTile(
 title: const Text('New York Killzone (12:00-16:00 UTC)'),
 value: _config.newYorkKillzone,
 onChanged: (v) => setState(() => _config = _config.copyWith(newYorkKillzone: v)),
 ),
 ],
 ),
 const SizedBox(height: 10),
 const Text('Active Open Trades', style: TextStyle(fontWeight: FontWeight.bold)),
 if (_openPositions.isEmpty)
 const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('No open positions.', style: TextStyle(color: Colors.white54)))
 else
 ..._openPositions.map((p) {
 final pnl = (p['profit'] as num?)?.toDouble() ?? 0;
 return Card(
 child: ListTile(
 title: Text('${p['symbol']} · ${p['type'] == 'POSITION_TYPE_BUY' ? 'BUY' : 'SELL'} ${p['volume']}'),
 subtitle: Text('Entry: ${p['openPrice']} | SL: ${p['stopLoss']} | TP: ${p['takeProfit']}'),
 trailing: Row(
 mainAxisSize: MainAxisSize.min,
 children: [
 Text('${pnl >= 0 ? '+' : ''}\$${pnl.toStringAsFixed(2)}',
 style: TextStyle(color: pnl >= 0 ? Colors.greenAccent : Colors.redAccent, fontWeight: FontWeight.bold)),
 IconButton(
 icon: const Icon(Icons.close, color: Colors.redAccent),
 onPressed: () async {
 final acctId = _acctId;
 if (acctId == null) return;
 try {
 await _api.closePosition(
 token: widget.credentials.metaApiToken,
 accountId: acctId,
 positionId: p['id'] as String,
 );
 _bootstrap();
 } catch (e) {
 _addLog('Close error: $e');
 }
 },
 ),
 ],
 ),
 ),
 );
 }),
 const SizedBox(height: 10),
 const Text('Activity Log', style: TextStyle(fontWeight: FontWeight.bold)),
 Container(
 margin: const EdgeInsets.only(top: 6),
 padding: const EdgeInsets.all(10),
 height: 160,
 decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(8)),
 child: ListView.builder(
 itemCount: _logs.length,
 itemBuilder: (_, i) => Text(_logs[i], style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
 ),
 ),
 ],
 ),
 ),
 );
 }
}
