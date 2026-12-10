import 'package:flutter/material.dart';
import '../models/crt_models.dart';
import '../services/meta_api_service.dart';
import '../services/secure_storage_service.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  PlatformType _platform = PlatformType.mt5;
  String _selectedPreset = KenyanBrokerPresets.servers.first;
  final _serverCtrl = TextEditingController(text: KenyanBrokerPresets.servers.first);
  final _accountCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _serverCtrl.dispose();
    _accountCtrl.dispose();
    _passwordCtrl.dispose();
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final creds = BrokerCredentials(
        platform: _platform,
        serverName: _serverCtrl.text.trim(),
        accountNumber: _accountCtrl.text.trim(),
        password: _passwordCtrl.text,
        metaApiToken: _tokenCtrl.text.trim(),
      );

      final accountId = await MetaApiService().provisionAndConnect(creds);
      final saved = BrokerCredentials(
        platform: creds.platform,
        serverName: creds.serverName,
        accountNumber: creds.accountNumber,
        password: creds.password,
        metaApiToken: creds.metaApiToken,
        metaApiAccountId: accountId,
      );
      await SecureStorageService().saveCredentials(saved);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => HomeScreen(credentials: saved)),
      );
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                const Text(
                  'Universal MT4/MT5 CRT Bot',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.amber),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Kenyan Broker Presets (Exness KE, HFM KE, Pepperstone KE, FXPesa/EGM, XM) + Any Custom Server',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<PlatformType>(
                  value: _platform,
                  decoration: const InputDecoration(labelText: 'Platform Type', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: PlatformType.mt5, child: Text('MetaTrader 5 (MT5)')),
                    DropdownMenuItem(value: PlatformType.mt4, child: Text('MetaTrader 4 (MT4)')),
                  ],
                  onChanged: (v) => setState(() => _platform = v ?? PlatformType.mt5),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedPreset,
                  decoration: const InputDecoration(labelText: 'Kenyan Broker Server Preset', border: OutlineInputBorder()),
                  items: KenyanBrokerPresets.servers
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      _selectedPreset = v;
                      _serverCtrl.text = v;
                    });
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _serverCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Broker Server Name (Editable)',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter broker server name' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _accountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Account Number', border: OutlineInputBorder()),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter account number' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordCtrl,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'Master Trading Password',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(_obscurePassword ? Icons.visibility : Icons.visibility_off),
                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  validator: (v) => (v == null || v.isEmpty) ? 'Enter master password' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _tokenCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'MetaApi Cloud Token', border: OutlineInputBorder()),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter MetaApi token' : null,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                ],
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: _loading ? null : _connect,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _loading
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Connect & Map Broker Symbols', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
