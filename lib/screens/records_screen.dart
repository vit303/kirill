// records_screen.dart
import 'package:flutter/material.dart';
import 'package:db/models/user.dart';
import 'package:db/services/postgres_service.dart';
import 'package:db/widgets/record_card.dart';

class RecordsScreen extends StatefulWidget {
  final UserRole userRole;
  final String? initialFilter;

  const RecordsScreen({
    super.key,
    required this.userRole,
    this.initialFilter,
  });

  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> with SingleTickerProviderStateMixin {
  final List<Map<String, dynamic>> _allRecords = [];
  List<Map<String, dynamic>> _displayedRecords = [];
  String _selectedTab = 'Все';
  final TextEditingController _searchController = TextEditingController();
  bool _isLoading = false;
  late TabController _tabController;

  final List<String> _tabs = [
    'Все',
    'Сотрудники',
    'Проекты',
    'Договоры',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _selectedTab = widget.initialFilter ?? 'Все';
    _tabController.index = _tabs.indexOf(_selectedTab);
    _loadRecords();
    _searchController.addListener(_applySearch);
    _tabController.addListener(_handleTabChange);
  }

  void _handleTabChange() {
    if (!_tabController.indexIsChanging) {
      setState(() {
        _selectedTab = _tabs[_tabController.index];
        _applyFilterAndSearch();
      });
    }
  }

  void _applySearch() {
    setState(() {
      _applyFilterAndSearch();
    });
  }

  void _applyFilterAndSearch() {
    List<Map<String, dynamic>> temp = List.from(_allRecords);

    if (_selectedTab != 'Все') {
      final targetType = switch (_selectedTab) {
        'Сотрудники' => 'Сотрудник',
        'Проекты' => 'Проект',
        'Договоры' => 'Договор',
        _ => '',
      };
      temp = temp.where((r) => r['type'] == targetType).toList();
    }

    if (_searchController.text.isNotEmpty) {
      final query = _searchController.text.toLowerCase();
      temp = temp.where((r) {
        return (r['title']?.toString() ?? '').toLowerCase().contains(query) ||
            (r['subtitle']?.toString() ?? '').toLowerCase().contains(query) ||
            (r['status']?.toString() ?? '').toLowerCase().contains(query);
      }).toList();
    }

    setState(() {
      _displayedRecords = temp;
    });
  }

  Future<void> _loadRecords() async {
    setState(() => _isLoading = true);
    _allRecords.clear();

    try {
      // Сотрудники
      final employees = await PostgresService.executeQuery('''
        SELECT 
          e.employee_id AS id,
          e.last_name || ' ' || e.first_name || ' ' || COALESCE(e.middle_name, '') AS fio,
          d.department_name AS department,
          pos.position_name AS position,
          e.work_experience AS experience,
          e.birth_date::date AS birth_date,
          'Сотрудник' AS type,
          e.employee_id AS real_id,  -- для редактирования/удаления
          'employees' AS table_name
        FROM employees e
        JOIN departments d ON e.department_id = d.department_id
        LEFT JOIN LATERAL (
          SELECT wr.position_id
          FROM work_records wr
          WHERE wr.employee_id = e.employee_id
            AND wr.record_type = 'Прием'
          ORDER BY wr.record_date DESC
          LIMIT 1
        ) wr ON true
        LEFT JOIN positions pos ON wr.position_id = pos.position_id
      ''');

      // Проекты
      final projects = await PostgresService.executeQuery('''
        SELECT 
          p.project_id AS id,
          p.project_name AS name,
          p.start_date::date AS start_date,
          p.end_date::date AS end_date,
          'В работе' AS status,
          string_agg(c.contract_number, ', ') AS contracts,
          'Проект' AS type,
          p.project_id AS real_id,
          'projects' AS table_name
        FROM projects p
        LEFT JOIN project_contract pc ON p.project_id = pc.project_id
        LEFT JOIN contracts c ON pc.contract_id = c.contract_id
        GROUP BY p.project_id
      ''');

      // Договоры
      final contracts = await PostgresService.executeQuery('''
        SELECT 
          c.contract_id AS id,
          c.contract_number AS number,
          c.contract_date::date AS contract_date,
          c.total_cost,
          o.org_name AS customer,
          'Договор' AS type,
          c.contract_id AS real_id,
          'contracts' AS table_name
        FROM contracts c
        JOIN organizations o ON c.customer_id = o.organization_id
      ''');

      // Формируем карточки
      for (var item in [...employees, ...projects, ...contracts]) {
        final type = item['type'] as String;
        final realId = item['real_id'];
        final tableName = item['table_name'] as String;

        Map<String, dynamic> card = {
          'type': type,
          'real_id': realId,
          'table_name': tableName,
        };

        if (type == 'Сотрудник') {
          final exp = item['experience'] as int? ?? 0;
          card.addAll({
            'title': item['fio'],
            'subtitle': '${item['department']} • ${item['position'] ?? '—'}',
            'status': exp >= 5 ? 'Опытный' : 'Начинающий',
            'date': item['birth_date']?.toString() ?? '—',
            'color': Colors.blue,
            'icon': Icons.person,
            'badges': ['Опыт: $exp лет'],
          });
        } else if (type == 'Проект') {
          card.addAll({
            'title': item['name'],
            'subtitle': 'Договоры: ${item['contracts'] ?? 'нет'}',
            'status': item['status'],
            'date': item['start_date']?.toString() ?? '—',
            'color': Colors.green,
            'icon': Icons.folder,
            'badges': ['По ${item['end_date'] ?? '—'}'],
          });
        } else if (type == 'Договор') {
          final cost = (item['total_cost']?.toString() ?? '0')
              .replaceAll(RegExp(r'[^0-9.]'), '');
          final costFormatted = double.tryParse(cost)?.toStringAsFixed(0) ?? '0';

          card.addAll({
            'title': item['number'],
            'subtitle': 'Заказчик: ${item['customer'] ?? '—'}',
            'status': 'Активен',
            'date': item['contract_date']?.toString() ?? '—',
            'color': Colors.orange,
            'icon': Icons.description,
            'badges': ['$costFormatted ₽'],
          });
        }

        _allRecords.add(card);
      }

      _applyFilterAndSearch();
    } catch (e) {
      print('Ошибка загрузки: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка загрузки: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ── Просмотр подробностей ───────────────────────────────────────────────
  void _showDetails(Map<String, dynamic> record) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(record['title'] ?? 'Без названия'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Тип: ${record['type']}'),
              Text('Статус: ${record['status']}'),
              Text('Дата: ${record['date']}'),
              const SizedBox(height: 12),
              Text('Описание: ${record['subtitle'] ?? '—'}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }

  // ── Редактирование записи ───────────────────────────────────────────────
  Future<void> _editRecord(Map<String, dynamic> record) async {
    final realId = record['real_id'];
    final table = record['table_name'] as String;

    if (realId == null || table.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Невозможно редактировать эту запись')),
      );
      return;
    }

    // Получаем текущие данные записи
    final currentData = await PostgresService.executeQuery('''
      SELECT * FROM $table WHERE ${table == 'employees' ? 'employee_id' : '${table}_id'} = $realId
    ''');

    if (currentData.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Запись не найдена')),
      );
      return;
    }

    final data = currentData.first;

    // Простейшие поля для редактирования (можно расширить)
    final controllers = <String, TextEditingController>{};

    if (table == 'employees') {
      controllers['last_name'] = TextEditingController(text: data['last_name']?.toString());
      controllers['first_name'] = TextEditingController(text: data['first_name']?.toString());
      controllers['middle_name'] = TextEditingController(text: data['middle_name']?.toString());
      controllers['work_experience'] = TextEditingController(text: data['work_experience']?.toString());
    } else if (table == 'projects') {
      controllers['project_name'] = TextEditingController(text: data['project_name']?.toString());
      controllers['start_date'] = TextEditingController(text: data['start_date']?.toString().substring(0, 10));
      controllers['end_date'] = TextEditingController(text: data['end_date']?.toString().substring(0, 10));
    } else if (table == 'contracts') {
      controllers['contract_number'] = TextEditingController(text: data['contract_number']?.toString());
      controllers['total_cost'] = TextEditingController(text: data['total_cost']?.toString());
      controllers['contract_date'] = TextEditingController(text: data['contract_date']?.toString().substring(0, 10));
    }

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Редактировать ${record['type']}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: controllers.entries.map((e) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: e.value,
                decoration: InputDecoration(
                  labelText: e.key.replaceAll('_', ' ').toUpperCase(),
                  border: const OutlineInputBorder(),
                ),
              ),
            )).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () async {
              final updates = <String, dynamic>{};
              for (var entry in controllers.entries) {
                final value = entry.value.text.trim();
                updates[entry.key] = value.isEmpty ? null : value;
              }

              final setParts = updates.entries.map((e) => "${e.key} = @${e.key}").join(', ');
              final sql = '''
                UPDATE $table 
                SET $setParts 
                WHERE ${table == 'employees' ? 'employee_id' : '${table}_id'} = $realId
              ''';

              final success = await PostgresService.executeUpdate(sql, updates);

              Navigator.pop(context);

              if (success) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Запись обновлена'), backgroundColor: Colors.green),
                );
                _loadRecords();
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Ошибка обновления'), backgroundColor: Colors.red),
                );
              }
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }

  // ── Удаление записи ─────────────────────────────────────────────────────
  Future<void> _deleteRecord(Map<String, dynamic> record) async {
    final realId = record['real_id'];
    final table = record['table_name'] as String;
    final title = record['title'] ?? 'запись';

    if (realId == null || table.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Подтверждение'),
        content: Text('Удалить $title?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final idField = table == 'employees' ? 'employee_id' : '${table}_id';
    final sql = 'DELETE FROM $table WHERE $idField = $realId';

    final success = await PostgresService.executeUpdate(sql, {});

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Запись удалена'), backgroundColor: Colors.green),
      );
      _loadRecords();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ошибка удаления'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: Theme.of(context).primaryColor,
          child: TabBar(
            controller: _tabController,
            tabs: _tabs.map((tab) => Tab(text: tab)).toList(),
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Поиск по записям...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        _applySearch();
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _displayedRecords.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _searchController.text.isEmpty ? Icons.inbox : Icons.search_off,
                            size: 80,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _searchController.text.isEmpty ? 'Нет записей' : 'Ничего не найдено',
                            style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: _displayedRecords.length,
                      itemBuilder: (context, index) {
                        final record = _displayedRecords[index];
                        return RecordCard(
                          record: record,
                          userRole: widget.userRole,
                          onTap: () => _showDetails(record),
                          onEdit: (widget.userRole == UserRole.admin ||
                                  widget.userRole == UserRole.moderator)
                              ? () => _editRecord(record)
                              : null,
                          onDelete: widget.userRole == UserRole.admin
                              ? () => _deleteRecord(record)
                              : null,
                        );
                      },
                    ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }
}