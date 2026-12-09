import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const CelenganApp());
}

class CelenganApp extends StatelessWidget {
  const CelenganApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CelenganKu',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF0F766E),
        brightness: Brightness.light,
      ),
      home: const HomePage(),
    );
  }
}

String formatRupiah(int amount) {
  final isNegative = amount < 0;
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    final posFromRight = digits.length - i;
    buffer.write(digits[i]);
    if (posFromRight > 1 && posFromRight % 3 == 1) {
      buffer.write('.');
    }
  }
  return '${isNegative ? '-' : ''}Rp ${buffer.toString()}';
}

String formatTanggal(DateTime dt) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(dt.day)}/${two(dt.month)}/${dt.year} ${two(dt.hour)}:${two(dt.minute)}';
}

class SavingsTx {
  final String id;
  final int amount;
  final String note;
  final DateTime date;

  SavingsTx({
    required this.id,
    required this.amount,
    required this.note,
    required this.date,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'amount': amount,
        'note': note,
        'date': date.toIso8601String(),
      };

  factory SavingsTx.fromJson(Map<String, dynamic> json) => SavingsTx(
        id: json['id'] as String,
        amount: json['amount'] as int,
        note: json['note'] as String,
        date: DateTime.parse(json['date'] as String),
      );
}

class SavingsGoal {
  final String id;
  final String title;
  final int targetAmount;
  final List<SavingsTx> transactions;

  SavingsGoal({
    required this.id,
    required this.title,
    required this.targetAmount,
    required this.transactions,
  });

  int get currentAmount =>
      transactions.fold(0, (sum, tx) => sum + tx.amount);

  double get progress {
    if (targetAmount <= 0) return 0;
    return (currentAmount / targetAmount).clamp(0.0, 1.0);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'targetAmount': targetAmount,
        'transactions': transactions.map((e) => e.toJson()).toList(),
      };

  factory SavingsGoal.fromJson(Map<String, dynamic> json) => SavingsGoal(
        id: json['id'] as String,
        title: json['title'] as String,
        targetAmount: json['targetAmount'] as int,
        transactions: (json['transactions'] as List<dynamic>)
            .map((e) => SavingsTx.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const _storageKey = 'celengan_goals_v1';
  List<SavingsGoal> _goals = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadGoals();
  }

  Future<void> _loadGoals() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw) as List<dynamic>;
      _goals = decoded
          .map((e) => SavingsGoal.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _saveGoals() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_goals.map((e) => e.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }

  int get _totalBalance =>
      _goals.fold(0, (sum, goal) => sum + goal.currentAmount);

  Future<void> _showAddGoalDialog() async {
    final titleCtrl = TextEditingController();
    final targetCtrl = TextEditingController();

    final created = await showDialog<SavingsGoal>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buat Target Tabungan'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nama Target',
                hintText: 'Misal: Dana Darurat, Laptop',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: targetCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Target Nominal (Rp)',
                hintText: 'Misal: 5000000',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              final title = titleCtrl.text.trim();
              final target = int.tryParse(targetCtrl.text.trim()) ?? 0;
              if (title.isEmpty || target <= 0) return;
              Navigator.pop(
                ctx,
                SavingsGoal(
                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                  title: title,
                  targetAmount: target,
                  transactions: [],
                ),
              );
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (created != null) {
      setState(() => _goals.insert(0, created));
      await _saveGoals();
    }
  }

  Future<void> _showTransactionSheet(SavingsGoal goal, bool isDeposit) async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    const quickAmounts = [10000, 20000, 50000, 100000];

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isDeposit ? 'Setor ke ${goal.title}' : 'Tarik dari ${goal.title}',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text('Saldo saat ini: ${formatRupiah(goal.currentAmount)}'),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: quickAmounts.map((val) {
                return ActionChip(
                  label: Text(formatRupiah(val)),
                  onPressed: () => amountCtrl.text = val.toString(),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Nominal (Rp)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Catatan (opsional)',
                hintText: 'Misal: Sisa uang jajan',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  final rawAmount = int.tryParse(amountCtrl.text.trim()) ?? 0;
                  if (rawAmount <= 0) return;

                  if (!isDeposit && rawAmount > goal.currentAmount) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Saldo target tidak mencukupi.'),
                      ),
                    );
                    return;
                  }

                  final tx = SavingsTx(
                    id: DateTime.now().millisecondsSinceEpoch.toString(),
                    amount: isDeposit ? rawAmount : -rawAmount,
                    note: noteCtrl.text.trim().isEmpty
                        ? (isDeposit ? 'Setor tabungan' : 'Tarik tabungan')
                        : noteCtrl.text.trim(),
                    date: DateTime.now(),
                  );

                  setState(() => goal.transactions.insert(0, tx));
                  await _saveGoals();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(isDeposit ? 'Tambah Saldo' : 'Konfirmasi Penarikan'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteGoal(SavingsGoal goal) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Target?'),
        content: Text(
          'Target "${goal.title}" beserta seluruh riwayat transaksinya akan dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _goals.removeWhere((g) => g.id == goal.id));
      await _saveGoals();
    }
  }

  void _openDetailSheet(SavingsGoal goal) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (ctx, scrollCtrl) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      goal.title,
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _deleteGoal(goal);
                    },
                  ),
                ],
              ),
              Text(
                '${formatRupiah(goal.currentAmount)} / ${formatRupiah(goal.targetAmount)}',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              Text(
                'Riwayat Transaksi',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Expanded(
                child: goal.transactions.isEmpty
                    ? const Center(child: Text('Belum ada transaksi.'))
                    : ListView.separated(
                        controller: scrollCtrl,
                        itemCount: goal.transactions.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final tx = goal.transactions[i];
                          final isPlus = tx.amount >= 0;
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              isPlus
                                  ? Icons.arrow_downward_rounded
                                  : Icons.arrow_upward_rounded,
                              color: isPlus ? Colors.teal : Colors.redAccent,
                            ),
                            title: Text(tx.note),
                            subtitle: Text(formatTanggal(tx.date)),
                            trailing: Text(
                              '${isPlus ? '+' : ''}${formatRupiah(tx.amount)}',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: isPlus ? Colors.teal : Colors.redAccent,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('CelenganKu'),
        centerTitle: false,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddGoalDialog,
        icon: const Icon(Icons.add),
        label: const Text('Target Baru'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                Card(
                  color: cs.primaryContainer,
                  elevation: 0,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total Tabungan Kamu',
                          style: TextStyle(color: cs.onPrimaryContainer),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          formatRupiah(_totalBalance),
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: cs.onPrimaryContainer,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_goals.length} pos celengan aktif',
                          style: TextStyle(color: cs.onPrimaryContainer),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (_goals.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: Text(
                        'Belum ada target tabungan.\nTekan "Target Baru" untuk mulai menabung.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else
                  ..._goals.map((goal) {
                    final pct = (goal.progress * 100).toStringAsFixed(0);
                    final isDone = goal.currentAmount >= goal.targetAmount;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _openDetailSheet(goal),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      goal.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  Chip(
                                    label: Text(isDone ? 'Tercapai' : '$pct%'),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              LinearProgressIndicator(
                                value: goal.progress,
                                minHeight: 8,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${formatRupiah(goal.currentAmount)} dari ${formatRupiah(goal.targetAmount)}',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.tonalIcon(
                                      onPressed: () =>
                                          _showTransactionSheet(goal, true),
                                      icon: const Icon(Icons.add),
                                      label: const Text('Setor'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () =>
                                          _showTransactionSheet(goal, false),
                                      icon: const Icon(Icons.remove),
                                      label: const Text('Tarik'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}
