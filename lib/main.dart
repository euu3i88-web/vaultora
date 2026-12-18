import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

void main() => runApp(const VaultoraApp());

const _ink = Color(0xFF101426);
const _panel = Color(0xFF1B2340);
const _purple = Color(0xFF8B7CFF);
const _mint = Color(0xFF5CE1C2);

class VaultoraApp extends StatelessWidget {
  const VaultoraApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Vaultora',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: _ink,
      colorScheme: ColorScheme.fromSeed(seedColor: _purple, brightness: Brightness.dark),
      useMaterial3: true,
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: _panel,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      ),
    ),
    home: const VaultGate(),
  );
}

class VaultGate extends StatefulWidget {
  const VaultGate({super.key});
  @override
  State<VaultGate> createState() => _VaultGateState();
}

class _VaultGateState extends State<VaultGate> {
  static const _storage = FlutterSecureStorage();
  final _crypto = _VaultCrypto();
  final _password = TextEditingController();
  bool _configured = false, _busy = false;
  String? _error;

  @override
  void initState() { super.initState(); _check(); }

  Future<void> _check() async {
    final salt = await _storage.read(key: 'vault_salt');
    if (mounted) setState(() => _configured = salt != null);
  }

  Future<void> _submit() async {
    final password = _password.text;
    if (password.length < 8) {
      setState(() => _error = 'Use at least 8 characters.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final saltText = await _storage.read(key: 'vault_salt');
      late final SecretKey key;
      final docs = await getApplicationSupportDirectory();
      final index = File('${docs.path}/vault.index');
      if (saltText == null) {
        final salt = _crypto.randomBytes(16);
        key = await _crypto.derive(password, salt);
        await _crypto.writeIndex(index, key, {'folders': [], 'files': []});
        await _storage.write(key: 'vault_salt', value: base64Encode(salt));
        if (mounted) setState(() => _configured = true);
      } else {
        key = await _crypto.derive(password, base64Decode(saltText));
        if (!await index.exists()) throw Exception('Vault index is missing.');
        await _crypto.readIndex(index, key); // Authenticates the password.
      }
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => VaultHome(keyMaterial: key)));
    } catch (_) {
      setState(() => _error = 'Incorrect password or vault data could not be unlocked.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() { _password.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(26), child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 30),
        Container(height: 88, width: 88, decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [_purple, Color(0xFF5B9BFF)]),
          borderRadius: BorderRadius.circular(28),
          boxShadow: [BoxShadow(color: _purple.withValues(alpha: .25), blurRadius: 28)],
        ), child: const Icon(Icons.shield_rounded, size: 48, color: Colors.white)),
        const SizedBox(height: 28),
        const Text('VAULTORA', style: TextStyle(fontSize: 15, letterSpacing: 5, fontWeight: FontWeight.w800, color: _mint)),
        const SizedBox(height: 12),
        Text(_configured ? 'Your private space.' : 'Your privacy,\nyour control.', style: const TextStyle(fontSize: 34, height: 1.12, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        Text(_configured ? 'Enter your master password to unlock your encrypted vault.' : 'Create a master password to protect your personal files offline.', style: TextStyle(color: Colors.white.withValues(alpha: .65), fontSize: 15, height: 1.5)),
        const SizedBox(height: 30),
        TextField(controller: _password, obscureText: true, onSubmitted: (_) => _submit(),
          decoration: InputDecoration(labelText: _configured ? 'Master password' : 'Create master password', prefixIcon: const Icon(Icons.lock_outline))),
        if (!_configured) ...[
          const SizedBox(height: 9),
          Text('Choose at least 8 characters. There is no password recovery.', style: TextStyle(color: Colors.white.withValues(alpha: .5), fontSize: 12)),
        ],
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 22),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _purple, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 18), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(_configured ? 'UNLOCK VAULT' : 'CREATE SECURE VAULT', style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
        ),
        const SizedBox(height: 22),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.wifi_off_rounded, size: 16, color: _mint),
          const SizedBox(width: 8),
          Text('OFFLINE • ENCRYPTED • PRIVATE', style: TextStyle(color: Colors.white.withValues(alpha: .45), fontSize: 10, letterSpacing: 1.1)),
        ]),
      ]),
    )))),
  );
}

class _VaultCrypto {
  final _aead = AesGcm.with256bits();
  final _pbkdf = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 210000, bits: 256);

  List<int> randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  Future<SecretKey> derive(String password, List<int> salt) =>
      _pbkdf.deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

  Future<List<int>> encrypt(List<int> bytes, SecretKey key) async {
    final box = await _aead.encrypt(bytes, secretKey: key);
    return [...box.nonce, ...box.mac.bytes, ...box.cipherText];
  }

  Future<List<int>> decrypt(List<int> packed, SecretKey key) async {
    if (packed.length < 28) throw Exception('Invalid encrypted data');
    final box = SecretBox(packed.sublist(28), nonce: packed.sublist(0, 12), mac: Mac(packed.sublist(12, 28)));
    return _aead.decrypt(box, secretKey: key);
  }

  Future<void> writeIndex(File file, SecretKey key, Map<String, dynamic> data) async =>
      file.writeAsBytes(await encrypt(utf8.encode(jsonEncode(data)), key), flush: true);

  Future<Map<String, dynamic>> readIndex(File file, SecretKey key) async =>
      jsonDecode(utf8.decode(await decrypt(await file.readAsBytes(), key))) as Map<String, dynamic>;
}

class VaultHome extends StatefulWidget {
  final SecretKey keyMaterial;
  const VaultHome({super.key, required this.keyMaterial});
  @override
  State<VaultHome> createState() => _VaultHomeState();
}

class _VaultHomeState extends State<VaultHome> {
  static const _secureStorage = FlutterSecureStorage();
  final _crypto = _VaultCrypto();
  late SecretKey _activeKey;
  Map<String, dynamic> _index = {'folders': [], 'files': []};
  String? _folderId;
  String _folderName = 'My Vault';
  bool _loading = true;

  Future<File> get _indexFile async {
    final d = await getApplicationSupportDirectory();
    return File('${d.path}/vault.index');
  }

  Future<Directory> get _vaultDir async {
    final d = await getApplicationSupportDirectory();
    final v = Directory('${d.path}/vault_data');
    if (!await v.exists()) await v.create(recursive: true);
    return v;
  }

  @override
  void initState() { super.initState(); _activeKey = widget.keyMaterial; _load(); }

  Future<void> _load() async {
    try {
      _index = await _crypto.readIndex(await _indexFile, _activeKey);
    } catch (_) {
      _index = {'folders': [], 'files': []};
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async => _crypto.writeIndex(await _indexFile, _activeKey, _index);
  String _id() => '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(999999)}';

  Future<void> _newFolder() async {
    final name = TextEditingController();
    final pass = TextEditingController();
    final result = await showDialog<List<String>>(context: context, builder: (c) => AlertDialog(
      title: const Text('Create folder'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Folder name')),
        const SizedBox(height: 12),
        TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Folder password (optional)')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('CANCEL')),
        FilledButton(onPressed: () {
          if (name.text.trim().isNotEmpty && (pass.text.isEmpty || pass.text.length >= 6)) {
            Navigator.pop(c, [name.text.trim(), pass.text]);
          }
        }, child: const Text('CREATE')),
      ],
    ));
    name.dispose(); pass.dispose();
    if (result == null) return;
    final folder = <String, dynamic>{'id': _id(), 'name': result[0], 'passwordSalt': '', 'passwordHash': ''};
    if (result[1].isNotEmpty) {
      final salt = _crypto.randomBytes(16);
      final derived = await _crypto.derive(result[1], salt);
      folder['passwordSalt'] = base64Encode(salt);
      folder['passwordHash'] = base64Encode(await derived.extractBytes());
    }
    (_index['folders'] as List).add(folder);
    await _save();
    if (mounted) setState(() {});
  }

  Future<void> _openFolder(Map<String, dynamic> folder) async {
    if ((folder['passwordHash'] as String).isNotEmpty) {
      final controller = TextEditingController();
      final entered = await showDialog<String>(context: context, builder: (c) => AlertDialog(
        title: Text('Unlock ${folder['name']}'),
        content: TextField(controller: controller, obscureText: true, onSubmitted: (v) => Navigator.pop(c, v), decoration: const InputDecoration(labelText: 'Folder password')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(c, controller.text), child: const Text('UNLOCK')),
        ],
      ));
      controller.dispose();
      if (entered == null) return;
      final derived = await _crypto.derive(entered, base64Decode(folder['passwordSalt']));
      final hash = base64Encode(await derived.extractBytes());
      if (hash != folder['passwordHash']) { _message('Incorrect folder password.'); return; }
    }
    if (mounted) setState(() { _folderId = folder['id']; _folderName = folder['name']; });
  }

  Future<void> _setFolderPassword(Map<String, dynamic> folder) async {
    final pass = TextEditingController();
    final confirm = TextEditingController();
    final result = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: Text('Change password: ${folder['name']}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'New password (blank removes it)')),
        const SizedBox(height: 12),
        TextField(controller: confirm, obscureText: true, decoration: const InputDecoration(labelText: 'Confirm new password')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('CANCEL')),
        FilledButton(onPressed: () {
          if (pass.text == confirm.text && (pass.text.isEmpty || pass.text.length >= 6)) Navigator.pop(c, true);
        }, child: const Text('SAVE')),
      ],
    ));
    if (result != true) { pass.dispose(); confirm.dispose(); return; }
    if (pass.text.isEmpty) {
      folder['passwordSalt'] = '';
      folder['passwordHash'] = '';
    } else {
      final salt = _crypto.randomBytes(16);
      final derived = await _crypto.derive(pass.text, salt);
      folder['passwordSalt'] = base64Encode(salt);
      folder['passwordHash'] = base64Encode(await derived.extractBytes());
    }
    pass.dispose(); confirm.dispose();
    await _save();
    if (mounted) setState(() {});
    _message('Folder password updated.');
  }

  Future<void> _importFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(allowMultiple: true, withData: true);
      if (result == null) return;
      for (final picked in result.files) {
        final bytes = picked.bytes;
        if (bytes == null) { _message('Could not read ${picked.name}.'); continue; }
        final id = _id();
        final encrypted = await _crypto.encrypt(bytes, _activeKey);
        final file = File('${(await _vaultDir).path}/$id.vlt');
        await file.writeAsBytes(encrypted, flush: true);
        (_index['files'] as List).add({
          'id': id, 'name': picked.name, 'size': picked.size,
          'folderId': _folderId, 'stored': '$id.vlt',
        });
      }
      await _save();
      if (mounted) setState(() {});
      _message('Encrypted copies added. Originals remain in their original locations.');
    } catch (e) { _message('Import failed: $e'); }
  }

  Future<void> _deleteFile(Map<String, dynamic> item) async {
    final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: const Text('Delete from vault?'),
      content: Text('Delete "${item['name']}" permanently from this vault?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('CANCEL')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('DELETE')),
      ],
    ));
    if (yes != true) return;
    try { await File('${(await _vaultDir).path}/${item['stored']}').delete(); } catch (_) {}
    (_index['files'] as List).removeWhere((x) => x['id'] == item['id']);
    await _save();
    if (mounted) setState(() {});
  }

  Future<void> _exportFile(Map<String, dynamic> item) async {
    try {
      final raw = await File('${(await _vaultDir).path}/${item['stored']}').readAsBytes();
      final clear = await _crypto.decrypt(raw, _activeKey);
      final temp = await getTemporaryDirectory();
      final safeName = (item['name'] as String).replaceAll(RegExp(r'[/\\]'), '_');
      final out = File('${temp.path}/$safeName');
      await out.writeAsBytes(clear, flush: true);
      _message('Decrypted copy saved temporarily in app cache. Delete it after use.');
    } catch (e) { _message('Could not decrypt file: $e'); }
  }

  Future<void> _changeMasterPassword() async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    final values = await showDialog<List<String>>(context: context, builder: (c) => AlertDialog(
      title: const Text('Change master password'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: current, obscureText: true, decoration: const InputDecoration(labelText: 'Current password')),
        const SizedBox(height: 12),
        TextField(controller: next, obscureText: true, decoration: const InputDecoration(labelText: 'New password (8+ characters)')),
        const SizedBox(height: 12),
        TextField(controller: confirm, obscureText: true, decoration: const InputDecoration(labelText: 'Confirm new password')),
        const SizedBox(height: 10),
        const Text('All vault files will be re-encrypted. There is no password recovery.', style: TextStyle(fontSize: 12)),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('CANCEL')),
        FilledButton(onPressed: () => Navigator.pop(c, [current.text, next.text, confirm.text]), child: const Text('CHANGE')),
      ],
    ));
    current.dispose(); next.dispose(); confirm.dispose();
    if (values == null) return;
    if (values[1].length < 8) { _message('New password must be at least 8 characters.'); return; }
    if (values[1] != values[2]) { _message('New passwords do not match.'); return; }

    final saltText = await _secureStorage.read(key: 'vault_salt');
    if (saltText == null) { _message('Vault password setup is missing.'); return; }
    setState(() => _loading = true);

    final parent = await _vaultDir;
    final docs = await getApplicationSupportDirectory();
    final stage = Directory('${docs.path}/vault_data_rekey');
    final backup = Directory('${docs.path}/vault_data_backup');
    final indexFile = await _indexFile;
    final stagedIndex = File('${docs.path}/vault.index.rekey');
    final backupIndex = File('${docs.path}/vault.index.backup');
    bool oldDataMoved = false, newDataMoved = false, oldIndexMoved = false;

    try {
      final oldKey = await _crypto.derive(values[0], base64Decode(saltText));
      await _crypto.readIndex(indexFile, oldKey); // Verify current password before changing anything.
      final newSalt = _crypto.randomBytes(16);
      final newKey = await _crypto.derive(values[1], newSalt);

      if (await stage.exists()) await stage.delete(recursive: true);
      if (await backup.exists()) await backup.delete(recursive: true);
      if (await stagedIndex.exists()) await stagedIndex.delete();
      await stage.create(recursive: true);

      for (final item in (_index['files'] as List).cast<Map<String, dynamic>>()) {
        final original = File('${parent.path}/${item['stored']}');
        final clear = await _crypto.decrypt(await original.readAsBytes(), oldKey);
        final cipher = await _crypto.encrypt(clear, newKey);
        await File('${stage.path}/${item['stored']}').writeAsBytes(cipher, flush: true);
      }
      await _crypto.writeIndex(stagedIndex, newKey, _index);

      await parent.rename(backup.path);
      oldDataMoved = true;
      await stage.rename(parent.path);
      newDataMoved = true;
      await indexFile.rename(backupIndex.path);
      oldIndexMoved = true;
      await stagedIndex.rename(indexFile.path);

      // Salt update is last: it is the credential needed to derive the new encryption key.
      await _secureStorage.write(key: 'vault_salt', value: base64Encode(newSalt));
      _activeKey = newKey;

      // Commit is complete now; cleanup failures must not trigger a rollback after
      // the new salt has been stored.
      try { if (await backup.exists()) await backup.delete(recursive: true); } catch (_) {}
      try { if (await backupIndex.exists()) await backupIndex.delete(); } catch (_) {}
      _message('Master password changed. Your vault has been re-encrypted.');
    } catch (e) {
      try {
        if (newDataMoved && await parent.exists()) await parent.delete(recursive: true);
        if (oldDataMoved && await backup.exists()) await backup.rename(parent.path);
        if (oldIndexMoved && await backupIndex.exists()) {
          if (await indexFile.exists()) await indexFile.delete();
          await backupIndex.rename(indexFile.path);
        }
      } catch (_) {}
      _message('Password change failed. Check available storage and do not clear app data. Details: $e');
    } finally {
      try { if (await stage.exists()) await stage.delete(recursive: true); } catch (_) {}
      try { if (await stagedIndex.exists()) await stagedIndex.delete(); } catch (_) {}
      if (mounted) setState(() => _loading = false);
    }
  }

  void _message(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _size(int n) {
    if (n < 1024) return '$n B';
    if (n < 1024 * 1024) return '${(n / 1024).toStringAsFixed(1)} KB';
    if (n < 1024 * 1024 * 1024) return '${(n / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(n / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final folders = (_index['folders'] as List).cast<Map<String, dynamic>>();
    final allFiles = (_index['files'] as List).cast<Map<String, dynamic>>();
    final files = allFiles.where((f) => f['folderId'] == _folderId).toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_folderId == null ? 'Vaultora' : _folderName, style: const TextStyle(fontWeight: FontWeight.w800)),
          Text('YOUR PRIVATE SPACE', style: TextStyle(fontSize: 9, letterSpacing: 2, color: _mint.withValues(alpha: .9))),
        ]),
        actions: [
          IconButton(tooltip: 'Change master password', onPressed: _loading ? null : _changeMasterPassword, icon: const Icon(Icons.password_rounded)),
          if (_folderId != null) IconButton(tooltip: 'Back to vault', onPressed: () => setState(() => _folderId = null), icon: const Icon(Icons.home_outlined)),
          IconButton(tooltip: 'Lock app', onPressed: () => Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const VaultGate()), (_) => false), icon: const Icon(Icons.lock_outline)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _purple, foregroundColor: Colors.white,
        onPressed: _loading ? null : _importFiles,
        icon: const Icon(Icons.add), label: const Text('ADD FILES'),
      ),
      body: _loading ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(18, 10, 18, 110), children: [
          Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF39346F), Color(0xFF202D50)]),
            borderRadius: BorderRadius.circular(24),
          ), child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Privacy protected.', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
              const SizedBox(height: 7),
              Text('Your files are encrypted on this device.', style: TextStyle(color: Colors.white.withValues(alpha: .7), fontSize: 12)),
            ])),
            const Icon(Icons.verified_user_rounded, size: 48, color: _mint),
          ])),
          const SizedBox(height: 25),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('FOLDERS', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.5)),
            TextButton.icon(onPressed: _newFolder, icon: const Icon(Icons.create_new_folder_outlined, size: 18), label: const Text('NEW')),
          ]),
          if (_folderId == null && folders.isEmpty) _empty('No folders yet', 'Create a folder to organise your private files.', Icons.folder_open_outlined),
          if (_folderId == null) ...folders.map(_folderTile),
          const SizedBox(height: 22),
          Text(_folderId == null ? 'VAULT FILES' : 'FILES IN $_folderName'.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.5)),
          const SizedBox(height: 10),
          if (files.isEmpty) _empty('Nothing here yet', 'Tap Add Files to encrypt photos, videos or documents.', Icons.lock_person_outlined),
          ...files.map(_fileTile),
          const SizedBox(height: 20),
          Text('IMPORTING CREATES AN ENCRYPTED COPY. THE ORIGINAL REMAINS IN ITS ORIGINAL LOCATION UNTIL YOU DELETE IT.', style: TextStyle(color: Colors.white.withValues(alpha: .45), fontSize: 11, height: 1.5)),
        ]),
      ),
    );
  }

  Widget _folderTile(Map<String, dynamic> folder) => Container(
    margin: const EdgeInsets.only(top: 9),
    decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(17)),
    child: ListTile(
      onTap: () => _openFolder(folder),
      leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: _purple.withValues(alpha: .16), borderRadius: BorderRadius.circular(13)), child: const Icon(Icons.folder_rounded, color: _purple)),
      title: Text(folder['name'], style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text((folder['passwordHash'] as String).isNotEmpty ? 'Password protected' : 'Private folder', style: TextStyle(color: Colors.white.withValues(alpha: .5), fontSize: 12)),
      trailing: PopupMenuButton<String>(
        onSelected: (v) { if (v == 'password') _setFolderPassword(folder); },
        itemBuilder: (_) => const [PopupMenuItem(value: 'password', child: Text('Change folder password'))],
      ),
    ),
  );

  Widget _fileTile(Map<String, dynamic> file) {
    final name = file['name'] as String;
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    final icon = ['jpg','jpeg','png','gif','webp','heic'].contains(ext) ? Icons.image_outlined :
      ['mp4','mov','mkv','avi'].contains(ext) ? Icons.movie_outlined :
      ['pdf','doc','docx','txt','xls','xlsx'].contains(ext) ? Icons.description_outlined : Icons.insert_drive_file_outlined;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        leading: Icon(icon, color: _mint, size: 27),
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${_size(file['size'] as int)} • encrypted', style: TextStyle(color: Colors.white.withValues(alpha: .5), fontSize: 11)),
        trailing: PopupMenuButton<String>(
          onSelected: (v) { if (v == 'export') _exportFile(file); if (v == 'delete') _deleteFile(file); },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'export', child: Text('Decrypt temporary copy')),
            PopupMenuItem(value: 'delete', child: Text('Delete from vault')),
          ],
        ),
      ),
    );
  }

  Widget _empty(String title, String subtitle, IconData icon) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 22),
    child: Column(children: [
      Icon(icon, size: 38, color: Colors.white.withValues(alpha: .25)),
      const SizedBox(height: 10),
      Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 5),
      Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withValues(alpha: .45), fontSize: 12)),
    ]),
  );
}
