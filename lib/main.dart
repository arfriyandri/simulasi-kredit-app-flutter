import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

void main() {
  Intl.defaultLocale = 'id_ID';
  runApp(const KreditApp());
}

class KreditApp extends StatelessWidget {
  const KreditApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Simulasi Kredit',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2563EB)),
        useMaterial3: true,
      ),
      home: const HomePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

enum Metode { flat, efektif, anuitas }

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _hargaCtrl = TextEditingController(text: '100000000');
  final _dpPersenCtrl = TextEditingController(text: '20');
  final _tenorCtrl = TextEditingController(text: '36'); // bulan
  final _bungaTahunanCtrl = TextEditingController(text: '12');
  final _adminCtrl = TextEditingController(text: '0');
  final _asuransiCtrl = TextEditingController(text: '0');
  final _provisiPersenCtrl = TextEditingController(text: '1');
  final _provisiNominalCtrl = TextEditingController(text: '0');

  Metode _metode = Metode.anuitas;

  NumberFormat get _rp => NumberFormat.currency(locale: 'id_ID', symbol: 'Rp', decimalDigits: 0);

  Map<String, dynamic>? _hasil; // ringkasan + jadwal

  @override
  void dispose() {
    _hargaCtrl.dispose();
    _dpPersenCtrl.dispose();
    _tenorCtrl.dispose();
    _bungaTahunanCtrl.dispose();
    _adminCtrl.dispose();
    _asuransiCtrl.dispose();
    _provisiPersenCtrl.dispose();
    _provisiNominalCtrl.dispose();
    super.dispose();
  }

  double _toDouble(String s) {
    return double.tryParse(s.replaceAll('.', '').replaceAll(',', '.')) ?? 0;
  }

  int _roundIdr(num value) {
    return value.round();
  }

  void _hitung() {
    final harga = _toDouble(_hargaCtrl.text);
    final dpPersen = _toDouble(_dpPersenCtrl.text); // %
    final tenor = _toDouble(_tenorCtrl.text).toInt();
    final bungaTahunan = _toDouble(_bungaTahunanCtrl.text); // %
    final admin = _toDouble(_adminCtrl.text);
    final asuransi = _toDouble(_asuransiCtrl.text);
    final provisiPersen = _toDouble(_provisiPersenCtrl.text);
    final provisiNominal = _toDouble(_provisiNominalCtrl.text);

    if (harga <= 0 || tenor <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Masukkan harga/plafon dan tenor yang valid.')),
      );
      return;
    }

    final dp = harga * dpPersen / 100.0;
    final provisi = provisiNominal > 0 ? provisiNominal : harga * provisiPersen / 100.0;

    // Pokok yang dibiayai (net principal): harga - DP + biaya (admin+asuransi+provisi)
    final pokok = max(0, harga - dp) + admin + asuransi + provisi;

    final rBulanan = bungaTahunan / 12.0 / 100.0;

    List<Map<String, num>> jadwal = [];
    int angsuranBulanan = 0;
    int totalBunga = 0;

    switch (_metode) {
      case Metode.flat:
        final bungaBulanan = pokok * rBulanan; // tetap
        final pokokBulanan = pokok / tenor; // tetap
        angsuranBulanan = _roundIdr(bungaBulanan + pokokBulanan);
        double sisa = pokok;
        for (int i = 1; i <= tenor; i++) {
          final bunga = _roundIdr(bungaBulanan);
          final pokokCicil = _roundIdr(pokokBulanan);
          final total = bunga + pokokCicil;
          sisa = max(0, sisa - pokokBulanan);
          jadwal.add({
            'bulan': i,
            'pokok': pokokCicil,
            'bunga': bunga,
            'total': total,
            'sisa': _roundIdr(sisa),
          });
          totalBunga += bunga;
        }
        break;

      case Metode.efektif:
        // Pokok per bulan tetap; bunga menurun berdasarkan sisa.
        final pokokBulanan = pokok / tenor;
        double sisa = pokok;
        for (int i = 1; i <= tenor; i++) {
          final bunga = _roundIdr(sisa * rBulanan);
          final pokokCicil = _roundIdr(pokokBulanan);
          final total = bunga + pokokCicil;
          sisa = max(0, sisa - pokokBulanan);
          jadwal.add({
            'bulan': i,
            'pokok': pokokCicil,
            'bunga': bunga,
            'total': total,
            'sisa': _roundIdr(sisa),
          });
          totalBunga += bunga;
        }
        // Angsuran bulan pertama sebagai referensi (yang terbesar)
        angsuranBulanan = (jadwal.first['total'] ?? 0).toInt();
        break;

      case Metode.anuitas:
        // Angsuran tetap: A = P * r / (1 - (1+r)^-n)
        final denom = 1 - pow(1 + rBulanan, -tenor);
        final a = denom == 0 ? pokok / tenor : pokok * rBulanan / denom;
        angsuranBulanan = _roundIdr(a);
        double sisa = pokok;
        for (int i = 1; i <= tenor; i++) {
          final bunga = _roundIdr(sisa * rBulanan);
          int pokokCicil = angsuranBulanan - bunga;
          // Hindari sisa negatif di cicilan terakhir
          if (i == tenor) {
            pokokCicil = _roundIdr(sisa);
          }
          final total = bunga + pokokCicil;
          sisa = max(0, sisa - pokokCicil);
          jadwal.add({
            'bulan': i,
            'pokok': pokokCicil,
            'bunga': bunga,
            'total': total,
            'sisa': _roundIdr(sisa),
          });
          totalBunga += bunga;
        }
        break;
    }

    final totalDibayar = jadwal.fold<int>(0, (sum, row) => sum + (row['total'] as int));

    setState(() {
      _hasil = {
        'pokok_bersih': _roundIdr(pokok),
        'dp': _roundIdr(dp),
        'provisi': _roundIdr(provisi),
        'angsuran_bulanan': angsuranBulanan,
        'total_bunga': totalBunga,
        'total_dibayar': totalDibayar,
        'jadwal': jadwal,
      };
    });
  }

  InputDecoration _dec(String label, {String? suffix}) => InputDecoration(
        labelText: label,
        suffixText: suffix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Simulasi Kredit'),
        centerTitle: true,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > 800;
          final form = _buildForm();
          final result = _buildResult();
          return Padding(
            padding: const EdgeInsets.all(16.0),
            child: isWide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: form),
                      const SizedBox(width: 16),
                      Expanded(child: result),
                    ],
                  )
                : ListView(
                    children: [form, const SizedBox(height: 16), result],
                  ),
          );
        },
      ),
    );
  }

  Widget _buildForm() {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Input Data', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            GridView(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 3.5,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                TextField(controller: _hargaCtrl, keyboardType: TextInputType.number, decoration: _dec('Harga/Plafon', suffix: 'Rp')),
                TextField(controller: _dpPersenCtrl, keyboardType: TextInputType.number, decoration: _dec('Uang Muka', suffix: '%')),
                TextField(controller: _tenorCtrl, keyboardType: TextInputType.number, decoration: _dec('Tenor', suffix: 'bulan')),
                TextField(controller: _bungaTahunanCtrl, keyboardType: TextInputType.number, decoration: _dec('Bunga Tahunan', suffix: '%/th')),
                TextField(controller: _adminCtrl, keyboardType: TextInputType.number, decoration: _dec('Biaya Admin', suffix: 'Rp')),
                TextField(controller: _asuransiCtrl, keyboardType: TextInputType.number, decoration: _dec('Asuransi', suffix: 'Rp')),
                TextField(controller: _provisiPersenCtrl, keyboardType: TextInputType.number, decoration: _dec('Provisi (%)', suffix: '%')),
                TextField(controller: _provisiNominalCtrl, keyboardType: TextInputType.number, decoration: _dec('Provisi (Nominal)', suffix: 'Rp')),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Metode: '),
                const SizedBox(width: 8),
                DropdownButton<Metode>(
                  value: _metode,
                  items: const [
                    DropdownMenuItem(value: Metode.flat, child: Text('Flat')),
                    DropdownMenuItem(value: Metode.efektif, child: Text('Efektif (menurun)')),
                    DropdownMenuItem(value: Metode.anuitas, child: Text('Anuitas')),
                  ],
                  onChanged: (v) => setState(() => _metode = v ?? Metode.anuitas),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: _hitung,
                  icon: const Icon(Icons.calculate_outlined),
                  label: const Text('Hitung'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResult() {
    if (_hasil == null) {
      return const SizedBox.shrink();
    }
    final jadwal = (_hasil!['jadwal'] as List<Map<String, num>>);
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Hasil Simulasi', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                _stat('Pokok Bersih', _rp.format(_hasil!['pokok_bersih'])),
                _stat('Uang Muka', _rp.format(_hasil!['dp'])),
                _stat('Provisi', _rp.format(_hasil!['provisi'])),
                _stat('Angsuran / bulan', _rp.format(_hasil!['angsuran_bulanan'])),
                _stat('Total Bunga', _rp.format(_hasil!['total_bunga'])),
                _stat('Total Dibayar', _rp.format(_hasil!['total_dibayar'])),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            const Text('Tabel Amortisasi'),
            const SizedBox(height: 8),
            SizedBox(
              height: 420,
              child: jadwal.isEmpty
                  ? const Center(child: Text('Belum ada data'))
                  : ListView.separated(
                      itemCount: jadwal.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final row = jadwal[i];
                        return ListTile(
                          dense: true,
                          title: Text('Bulan ${row['bulan']}'),
                          subtitle: Text('Pokok: ${_rp.format(row['pokok'])}  •  Bunga: ${_rp.format(row['bunga'])}'),
                          trailing: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(_rp.format(row['total'])),
                              Text('Sisa: ${_rp.format(row['sisa'])}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: Colors.grey.shade100,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
