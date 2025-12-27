// documents_screen.dart
import 'dart:io';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../services/postgres_service.dart';

class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key});

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  final TextEditingController _sqlController = TextEditingController();

  List<Map<String, dynamic>> result = [];
  bool isLoading = false;
  String error = '';

  // 3 готовых запроса, адаптированных под новую БД
  final List<String> _predefinedQueries = [
    // 1. Все сотрудники
    """
    SELECT * FROM employees;
    """,

    // 2. Сотрудники с опытом >5 лет
    """
    SELECT 
      last_name || ' ' || first_name || ' ' || COALESCE(middle_name, '') AS fio,
      work_experience,
      birth_date,
      gender
    FROM employees
    WHERE work_experience > 5
    ORDER BY work_experience DESC;
    """,

    // 3. Проекты и их стоимость
    """
    SELECT 
      p.project_name,
      p.start_date,
      p.end_date,
      c.total_cost
    FROM projects p
    JOIN contracts c ON p.contract_id = c.contract_id
    ORDER BY c.total_cost DESC;
    """,
  ];

  final List<String> _queryNames = [
    'Все сотрудники',
    'Сотрудники с опытом >5 лет',
    'Проекты по стоимости',
  ];

  @override
  void initState() {
    super.initState();
    _sqlController.text = _predefinedQueries[0];
  }

  Future<void> _executeQuery() async {
    final query = _sqlController.text.trim();
    if (query.isEmpty) {
      setState(() => error = 'Введите SQL-запрос');
      return;
    }

    setState(() {
      isLoading = true;
      error = '';
      result = [];
    });

    try {
      final data = await PostgresService.executeQuery(query);
      setState(() => result = data);
    } catch (e) {
      setState(() => error = 'Ошибка выполнения запроса: $e');
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> _exportToCsv() async {
    if (result.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Нет данных для экспорта')),
      );
      return;
    }

    final csv = const ListToCsvConverter().convert([
      result.first.keys.toList(),
      ...result.map((row) => row.values.toList()),
    ]);

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/query_result.csv');
    await file.writeAsString(csv);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Экспортировано в ${file.path}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Документы'),
        actions: [
          if (result.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.download),
              onPressed: _exportToCsv,
              tooltip: 'Экспорт в CSV',
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            DropdownButton<int>(
              value: null,
              hint: const Text('Выберите готовый запрос'),
              isExpanded: true,
              items: _queryNames.asMap().entries.map((e) {
                return DropdownMenuItem(value: e.key, child: Text(e.value));
              }).toList(),
              onChanged: (index) {
                if (index != null) {
                  _sqlController.text = _predefinedQueries[index];
                  result = [];
                  error = '';
                }
              },
            ),
            const SizedBox(height: 16),

            TextField(
              controller: _sqlController,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'SQL-запрос (только SELECT)',
                border: OutlineInputBorder(),
                hintText: 'Введите свой запрос...',
              ),
            ),
            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: isLoading ? null : _executeQuery,
                child: isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Выполнить запрос'),
              ),
            ),

            if (error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(error, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
              ),

            const SizedBox(height: 10),

            Expanded(
              child: result.isEmpty
                  ? Center(
                      child: Text(
                        error.isEmpty ? 'Результаты появятся после выполнения запроса' : '',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SingleChildScrollView(
                        child: DataTable(
                          headingRowHeight: 56,
                          columns: result.first.keys
                              .map((key) => DataColumn(
                                    label: Text(key.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold)),
                                  ))
                              .toList(),
                          rows: result
                              .map((row) => DataRow(
                                    cells: row.values
                                        .map((v) => DataCell(Text(v?.toString() ?? '', overflow: TextOverflow.ellipsis)))
                                        .toList(),
                                  ))
                              .toList(),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _sqlController.dispose();
    super.dispose();
  }
}