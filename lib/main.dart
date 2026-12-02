import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart'; // Dibuat otomatis oleh flutterfire configure

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Inisialisasi Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  runApp(const BudgetApp());
}

// Model Data Utama
enum PaymentMethod { cash, tf }

class SubCategory {
  final String name;
  final double allocatedAmount;
  SubCategory({required this.name, required this.allocatedAmount});
}

class BudgetCategory {
  final String id;
  final String name;
  final PaymentMethod paymentMethod;
  final List<SubCategory> subCategories;

  BudgetCategory({
    required this.id,
    required this.name,
    required this.paymentMethod,
    required this.subCategories,
  });

  // Total alokasi per kategori utama
  double get totalAllocated {
    return subCategories.fold(0, (sum, item) => sum + item.allocatedAmount);
  }
}

class Expense {
  final String categoryId;
  final String title;
  final double amount;
  final DateTime date;

  Expense({
    required this.categoryId,
    required this.title,
    required this.amount,
    required this.date,
  });

  // Konversi ke format JSON untuk disimpan ke Firestore
  Map<String, dynamic> toJson() => {
    'categoryId': categoryId,
    'title': title,
    'amount': amount,
    'date': date.toIso8601String(),
  };
}

class BudgetApp extends StatelessWidget {
  const BudgetApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aplikasi Alokasi & Pengeluaran',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: const BudgetHomePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class BudgetHomePage extends StatefulWidget {
  const BudgetHomePage({super.key});

  @override
  State<BudgetHomePage> createState() => _BudgetHomePageState();
}

class _BudgetHomePageState extends State<BudgetHomePage> {
  // Data Master Alokasi Keuangan Sesuai Rincian Anda
  final List<BudgetCategory> categories = [
    BudgetCategory(
      id: '1',
      name: 'Jajan',
      paymentMethod: PaymentMethod.tf,
      subCategories: [
        SubCategory(name: 'Makan/minum diluar', allocatedAmount: 100000),
        SubCategory(name: 'Main', allocatedAmount: 200000),
      ],
    ),
    BudgetCategory(
      id: '2',
      name: 'Kas',
      paymentMethod: PaymentMethod.cash,
      subCategories: [
        SubCategory(name: 'Kas Paskib', allocatedAmount: 25000),
        SubCategory(name: 'Kas Badmin', allocatedAmount: 45000),
        SubCategory(name: 'Kas Sekolah', allocatedAmount: 20000),
      ],
    ),
    BudgetCategory(
      id: '3',
      name: 'Sehari-hari',
      paymentMethod: PaymentMethod.tf,
      subCategories: [
        SubCategory(name: 'Kuota', allocatedAmount: 60000),
      ],
    ),
    BudgetCategory(
      id: '4',
      name: 'Investasi',
      paymentMethod: PaymentMethod.tf,
      subCategories: [
        SubCategory(name: 'Buku', allocatedAmount: 50000),
      ],
    ),
    BudgetCategory(
      id: '5',
      name: 'Lainnya',
      paymentMethod: PaymentMethod.cash,
      subCategories: [
        SubCategory(name: 'Parfum', allocatedAmount: 150000),
        SubCategory(name: 'Skincare', allocatedAmount: 60000),
      ],
    ),
  ];

  // Daftar Transaksi Pengeluaran Bulan Ini
  List<Expense> expenses = [];

  // Menghitung total pengeluaran pada kategori tertentu
  double getSpentForCategory(String categoryId) {
    return expenses
        .where((e) => e.categoryId == categoryId)
        .fold(0, (sum, item) => sum + item.amount);
  }

  // FITUR: Tombol Bulan Baru (Arsip ke Firestore & Reset Pengeluaran)
  Future<void> _startNewMonth(BuildContext context) async {
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mulai Bulan Baru?'),
        content: const Text(
          'Tindakan ini akan mengarsipkan data pengeluaran bulan ini ke Firestore dan mereset sisa uang kembali ke alokasi awal.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ya, Mulai Bulan Baru'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        String monthKey = "${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}";
        
        // Simpan arsip ke Firestore
        await FirebaseFirestore.instance.collection('monthly_archives').doc(monthKey).set({
          'timestamp': DateTime.now(),
          'total_expenses': expenses.fold(0.0, (sum, e) => sum + e.amount),
          'expenses': expenses.map((e) => e.toJson()).toList(),
        });

        // Reset pengeluaran lokal
        setState(() {
          expenses.clear();
        });

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Berhasil! Data bulan $monthKey telah diarsipkan ke Firestore.')),
        );
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan ke Firestore: $e')),
        );
      }
    }
  }

  // Form Modal untuk Mencatat Pengeluaran Baru
  void _showAddExpenseModal(BuildContext context) {
    String? selectedCategoryId;
    final titleController = TextEditingController();
    final amountController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: StatefulBuilder(
            builder: (context, setModalState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Catat Pengeluaran Baru',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: 'Pilih Kategori Anggaran'),
                    value: selectedCategoryId,
                    items: categories.map((cat) {
                      return DropdownMenuItem(
                        value: cat.id,
                        child: Text('${cat.name} (Alokasi: Rp ${cat.totalAllocated.toStringAsFixed(0)})'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      setModalState(() {
                        selectedCategoryId = val;
                      });
                    },
                  ),
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(labelText: 'Keterangan (Cth: Beli Es Teh)'),
                  ),
                  TextField(
                    controller: amountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Nominal Pengeluaran (Rp)'),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        if (selectedCategoryId != null &&
                            titleController.text.isNotEmpty &&
                            amountController.text.isNotEmpty) {
                          setState(() {
                            expenses.add(Expense(
                              categoryId: selectedCategoryId!,
                              title: titleController.text,
                              amount: double.parse(amountController.text),
                              date: DateTime.now(),
                            ));
                          });
                          Navigator.pop(context);
                        }
                      },
                      child: const Text('Simpan Pengeluaran'),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    double totalAllocatedAll = categories.fold(0, (sum, cat) => sum + cat.totalAllocated);
    double totalSpentAll = expenses.fold(0, (sum, item) => sum + item.amount);
    double remainingAll = totalAllocatedAll - totalSpentAll;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Sisa Anggaran Bulanan'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Mulai Bulan Baru',
            onPressed: () => _startNewMonth(context),
          ),
        ],
      ),
      body: Column(
        children: [
          // Kartu Ringkasan Atas
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.blue.shade50,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildSummaryCard('Total Anggaran', totalAllocatedAll, Colors.blue),
                _buildSummaryCard('Total Terpakai', totalSpentAll, Colors.orange),
                _buildSummaryCard('Sisa Uang', remainingAll, Colors.green),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Sisa Saldo Per Kategori:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade400,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(110, 36),
                  ),
                  onPressed: () => _startNewMonth(context),
                  icon: const Icon(Icons.restart_alt, size: 18),
                  label: const Text('Bulan Baru'),
                ),
              ],
            ),
          ),
          // List Sisa Saldo Tiap Kategori
          Expanded(
            child: ListView.builder(
              itemCount: categories.length,
              itemBuilder: (context, index) {
                final cat = categories[index];
                final spent = getSpentForCategory(cat.id);
                final remaining = cat.totalAllocated - spent;
                final isCash = cat.paymentMethod == PaymentMethod.cash;

                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: ListTile(
                    title: Text(
                      '${cat.name} (${isCash ? 'Cash' : 'TF'})',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      'Alokasi: Rp ${cat.totalAllocated.toStringAsFixed(0)} | Terpakai: Rp ${spent.toStringAsFixed(0)}',
                    ),
                    trailing: Text(
                      'Sisa\nRp ${remaining.toStringAsFixed(0)}',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: remaining < 0 ? Colors.red : Colors.green.shade700,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddExpenseModal(context),
        label: const Text('Catat Pengeluaran'),
        icon: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildSummaryCard(String title, double amount, Color color) {
    return Column(
      children: [
        Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 4),
        Text(
          'Rp ${amount.toStringAsFixed(0)}',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }
}