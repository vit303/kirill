// crud_screen.dart
import 'package:flutter/material.dart';
import '../services/postgres_service.dart';

class CrudScreen extends StatefulWidget {
  final String tableName;
  final String displayName;

  const CrudScreen({
    super.key,
    required this.tableName,
    this.displayName = '',
  });

  @override
  State<CrudScreen> createState() => _CrudScreenState();
}

class _CrudScreenState extends State<CrudScreen> {
  List<Map<String, dynamic>> rows = [];
  bool isLoading = true;
  String errorMessage = '';
  final TextEditingController _searchController = TextEditingController();

  late String _tableLower;
  late String _pkColumn;        // имя первичного ключа (city_id, bank_id и т.д.)
  late String _pkDisplayName;   // для отображения в заголовке столбца

  @override
  void initState() {
    super.initState();
    _tableLower = widget.tableName.toLowerCase();

    // Определяем первичный ключ для каждой таблицы
    switch (_tableLower) {
      case 'cities':
        _pkColumn = 'city_id';
        break;
      case 'banks':
        _pkColumn = 'bank_id';
        break;
      case 'positions':
        _pkColumn = 'position_id';
        break;
      case 'employee_categories':
        _pkColumn = 'category_id';
        break;
      case 'specialties':
        _pkColumn = 'specialty_id';
        break;
      case 'departments':
        _pkColumn = 'department_id';
        break;
      case 'streets':
        _pkColumn = 'street_id';
        break;
      case 'organizations':
        _pkColumn = 'organization_id';
        break;
      default:
        _pkColumn = 'id'; // fallback
    }

    // Красивое название для столбца PK
    _pkDisplayName = _pkColumn
        .split('_')
        .map((word) => word[0].toUpperCase() + word.substring(1))
        .join(' ');

    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    try {
      final query = '''
        SELECT * 
        FROM "$_tableLower" 
        ORDER BY $_pkColumn
      ''';

      final data = await PostgresService.executeQuery(query);
      setState(() => rows = data);
    } catch (e) {
      setState(() {
        errorMessage = 'Ошибка загрузки: $e';
      });
      print('Ошибка в $_tableLower: $e');
    } finally {
      setState(() => isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _filteredRows {
    if (_searchController.text.isEmpty) return rows;

    final query = _searchController.text.toLowerCase();
    return rows.where((row) {
      return row.values.any((value) =>
          value != null && value.toString().toLowerCase().contains(query));
    }).toList();
  }

  // ── Добавление записи ──────────────────────────────────────────────────
  void _showAddDialog() {
    final controllers = <String, TextEditingController>{};
    final columns = rows.isEmpty
        ? []
        : rows.first.keys.where((k) => k != _pkColumn).toList();

    for (var col in columns) {
      controllers[col] = TextEditingController();
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Добавить в ${widget.displayName.isEmpty ? widget.tableName : widget.displayName}'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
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
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
          ElevatedButton(
            onPressed: () async {
              final params = <String, dynamic>{};
              for (var entry in controllers.entries) {
                final val = entry.value.text.trim();
                params[entry.key] = val.isEmpty ? null : val;
              }

              final sql = '''
                INSERT INTO "$_tableLower" (${columns.join(', ')})
                VALUES (${columns.map((c) => '@$c').join(', ')})
              ''';

              final success = await PostgresService.executeUpdate(sql, params);
              Navigator.pop(context);

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(success ? 'Запись добавлена' : 'Ошибка добавления'),
                  backgroundColor: success ? Colors.green : Colors.red,
                ),
              );

              if (success) await _loadData();
            },
            child: const Text('Добавить'),
          ),
        ],
      ),
    );
  }

  // ── Редактирование записи ──────────────────────────────────────────────
  void _showEditDialog(Map<String, dynamic> row) {
    final controllers = <String, TextEditingController>{};
    final columns = row.keys.where((k) => k != _pkColumn).toList();

    for (var col in columns) {
      controllers[col] = TextEditingController(text: row[col]?.toString() ?? '');
    }

    final pkValue = row[_pkColumn];

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Редактировать запись № $pkValue'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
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
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
          ElevatedButton(
            onPressed: () async {
              final params = <String, dynamic>{};
              for (var entry in controllers.entries) {
                final val = entry.value.text.trim();
                params[entry.key] = val.isEmpty ? null : val;
              }

              final setClause = columns.map((c) => '$c = @$c').join(', ');
              final sql = '''
                UPDATE "$_tableLower"
                SET $setClause
                WHERE $_pkColumn = $pkValue
              ''';

              final success = await PostgresService.executeUpdate(sql, params);
              Navigator.pop(context);

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(success ? 'Запись обновлена' : 'Ошибка обновления'),
                  backgroundColor: success ? Colors.green : Colors.red,
                ),
              );

              if (success) await _loadData();
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }

  // ── Удаление записи ────────────────────────────────────────────────────
  void _showDeleteDialog(Map<String, dynamic> row) {
    final pkValue = row[_pkColumn];

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить запись?'),
        content: Text('№ $pkValue (${widget.displayName.isEmpty ? widget.tableName : widget.displayName})'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              final sql = '''
                DELETE FROM "$_tableLower"
                WHERE $_pkColumn = $pkValue
              ''';
              final success = await PostgresService.executeUpdate(sql, {});
              Navigator.pop(context);

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(success ? 'Запись удалена' : 'Ошибка удаления'),
                  backgroundColor: success ? Colors.green : Colors.red,
                ),
              );

              if (success) await _loadData();
            },
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.displayName.isNotEmpty ? widget.displayName : widget.tableName;

    return Scaffold(
      appBar: AppBar(
        title: Text('Справочник: $title'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'Поиск...',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                      )
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : errorMessage.isNotEmpty
                    ? Center(child: Text(errorMessage, style: const TextStyle(color: Colors.red)))
                    : _filteredRows.isEmpty
                        ? const Center(child: Text('Нет данных'))
                        : SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              columns: [
                                DataColumn(label: Text(_pkDisplayName)),
                                ..._filteredRows.first.keys
                                    .where((k) => k != _pkColumn)
                                    .map((k) => DataColumn(label: Text(k.toUpperCase()))),
                                const DataColumn(label: Text('ДЕЙСТВИЯ')),
                              ],
                              rows: _filteredRows.map((row) {
                                final cells = [
                                  DataCell(Text(row[_pkColumn]?.toString() ?? '—')),
                                  ...row.keys
                                      .where((k) => k != _pkColumn)
                                      .map((k) => DataCell(Text(row[k]?.toString() ?? ''))),
                                  DataCell(
                                    Row(
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.edit, color: Colors.blue),
                                          onPressed: () => _showEditDialog(row),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.delete, color: Colors.red),
                                          onPressed: () => _showDeleteDialog(row),
                                        ),
                                      ],
                                    ),
                                  ),
                                ];
                                return DataRow(cells: cells);
                              }).toList(),
                            ),
                          ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddDialog,
        child: const Icon(Icons.add),
        tooltip: 'Добавить запись',
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}