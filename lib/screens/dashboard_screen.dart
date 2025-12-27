// dashboard_screen.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:db/services/postgres_service.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _isLoading = true;

  int totalEmployees = 0;
  int totalProjects = 0;
  int totalDepartments = 0;
  int totalContracts = 0;

  List<PieChartSectionData> roleDistribution = [];
  List<BarChartGroupData> projectsByDepartment = [];
  List<BarChartGroupData> topCities = [];
  List<String> cityNames = [];
  List<PieChartSectionData> employeeCategories = [];

  final List<String> departmentNames = [
    'Конструкторский',
    'Инженерный',
    'Технический',
    'Лабораторный',
    'Обслуживающий',
    'Прочий',
  ];

  // Ключи для захвата графиков в PNG
  final GlobalKey _pieRoleKey = GlobalKey();
  final GlobalKey _barDepartmentKey = GlobalKey();
  final GlobalKey _barCityKey = GlobalKey();
  final GlobalKey _pieCategoryKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _loadAnalytics();
  }

  Future<void> _loadAnalytics() async {
    setState(() => _isLoading = true);

    try {
      // Основные показатели
      final employeeResult = await PostgresService.executeQuery('SELECT COUNT(*) AS count FROM employees');
      final projectResult = await PostgresService.executeQuery('SELECT COUNT(*) AS count FROM projects');
      final departmentResult = await PostgresService.executeQuery('SELECT COUNT(*) AS count FROM departments');
      final contractResult = await PostgresService.executeQuery('SELECT COUNT(*) AS count FROM contracts');

      totalEmployees = int.tryParse(employeeResult.first['count'].toString()) ?? 0;
      totalProjects = int.tryParse(projectResult.first['count'].toString()) ?? 0;
      totalDepartments = int.tryParse(departmentResult.first['count'].toString()) ?? 0;
      totalContracts = int.tryParse(contractResult.first['count'].toString()) ?? 0;

      // Распределение ролей (примерные данные)
      roleDistribution = [
        PieChartSectionData(value: totalEmployees.toDouble() * 0.4, color: Colors.blue, title: 'Конструкторы', radius: 60, titleStyle: const TextStyle(color: ui.Color.fromARGB(255, 0, 0, 0), fontSize: 12, fontWeight: FontWeight.bold)),
        PieChartSectionData(value: totalEmployees.toDouble() * 0.3, color: Colors.green, title: 'Инженеры', radius: 60, titleStyle: const TextStyle(color: ui.Color.fromARGB(255, 0, 0, 0), fontSize: 12, fontWeight: FontWeight.bold)),
        PieChartSectionData(value: totalEmployees.toDouble() * 0.2, color: Colors.orange, title: 'Техники', radius: 60, titleStyle: const TextStyle(color: ui.Color.fromARGB(255, 0, 0, 0), fontSize: 12, fontWeight: FontWeight.bold)),
        PieChartSectionData(value: totalEmployees.toDouble() * 0.1, color: Colors.purple, title: 'Лаборанты', radius: 60, titleStyle: const TextStyle(color: ui.Color.fromARGB(255, 2, 1, 1), fontSize: 12, fontWeight: FontWeight.bold)),
      ];

      // Проекты по отделам (примерные данные)
      projectsByDepartment = List.generate(departmentNames.length, (i) {
        final values = [15, 12, 10, 8, 6, 4];
        return BarChartGroupData(
          x: i,
          barRods: [BarChartRodData(toY: values[i].toDouble(), color: Colors.blue)],
        );
      });

      // Топ городов по сотрудникам
      final cityData = await PostgresService.executeQuery('''
        SELECT c.city_name, COUNT(e.employee_id) AS count
        FROM cities c
        JOIN employees e ON c.city_id = e.city_id
        GROUP BY c.city_name
        ORDER BY count DESC
        LIMIT 5
      ''');

      topCities = cityData.asMap().entries.map((e) {
        return BarChartGroupData(
          x: e.key,
          barRods: [BarChartRodData(toY: double.parse(e.value['count'].toString()), color: Colors.green)],
        );
      }).toList();

      cityNames = cityData.map((e) => e['city_name'].toString()).toList();

      // Категории сотрудников
      final categoryData = await PostgresService.executeQuery('''
  SELECT 
    category_name,
    0 AS count   -- заглушка, пока нет связи
  FROM employee_categories
  ORDER BY category_name;
''');

employeeCategories = categoryData.map((row) {
  final count = double.tryParse(row['count'].toString()) ?? 0.0;
  final colors = [Colors.blue, Colors.green, Colors.orange, Colors.purple, Colors.red];
  return PieChartSectionData(
    value: count > 0 ? count : 1.0, // минимум 1, чтобы не было пустой диаграммы
    color: colors[row['category_name'].toString().hashCode % colors.length],
    title: row['category_name'].toString(),
    radius: 60,
    titleStyle: const TextStyle(color: ui.Color.fromARGB(255, 0, 0, 0), fontSize: 12),
  );
}).toList();

    } catch (e) {
      print('Ошибка загрузки аналитики: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _exportChartToPng(GlobalKey key, String fileName) async {
    try {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final pngBytes = byteData!.buffer.asUint8List();

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$fileName.png');
      await file.writeAsBytes(pngBytes);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('График сохранён: ${file.path}')),
      );
    } catch (e) {
      print('Ошибка экспорта: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Ключевые метрики
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    children: [
                      _buildMetricCard('Сотрудников', totalEmployees.toString(),  Colors.blue, Icons.people),
                      _buildMetricCard('Проектов', totalProjects.toString(), Colors.green, Icons.assignment),
                      _buildMetricCard('Отделов', totalDepartments.toString(), Colors.orange, Icons.business_center),
                      _buildMetricCard('Договоров', totalContracts.toString(), Colors.purple, Icons.description),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // Распределение ролей
                  Card(
                    elevation: 6,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Распределение ролей', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                              IconButton(
                                icon: const Icon(Icons.download),
                                onPressed: () => _exportChartToPng(_pieRoleKey, 'role_distribution'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          RepaintBoundary(
                            key: _pieRoleKey,
                            child: Container(
                              color: Colors.white,
                              child: SizedBox(
                                height: 240,
                                child: PieChart(
                                  PieChartData(
                                    sections: roleDistribution,
                                    centerSpaceRadius: 50,
                                    sectionsSpace: 4,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Проекты по отделам
                  Card(
                    elevation: 6,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Проекты по отделам', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                              IconButton(
                                icon: const Icon(Icons.download),
                                onPressed: () => _exportChartToPng(_barDepartmentKey, 'projects_by_department'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          RepaintBoundary(
                            key: _barDepartmentKey,
                            child: Container(
                              color: Colors.white,
                              child: SizedBox(
                                height: 280,
                                child: BarChart(
                                  BarChartData(
                                    barGroups: projectsByDepartment,
                                    titlesData: FlTitlesData(
                                      bottomTitles: AxisTitles(
                                        sideTitles: SideTitles(
                                          showTitles: true,
                                          getTitlesWidget: (value, meta) {
                                            final index = value.toInt();
                                            if (index < 0 || index >= departmentNames.length) return const Text('');
                                            return RotatedBox(
                                              quarterTurns: 3,
                                              child: Text(departmentNames[index], style: const TextStyle(fontSize: 12)),
                                            );
                                          },
                                          reservedSize: 100,
                                        ),
                                      ),
                                      leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40)),
                                    ),
                                    gridData: FlGridData(show: true, drawHorizontalLine: true),
                                    borderData: FlBorderData(show: true),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Топ городов по сотрудникам
                  Card(
                    elevation: 6,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Топ городов по сотрудникам', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                              IconButton(
                                icon: const Icon(Icons.download),
                                onPressed: () => _exportChartToPng(_barCityKey, 'top_cities'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          RepaintBoundary(
                            key: _barCityKey,
                            child: Container(
                              color: Colors.white,
                              child: SizedBox(
                                height: 280,
                                child: BarChart(
                                  BarChartData(
                                    alignment: BarChartAlignment.spaceAround,
                                    barGroups: topCities,
                                    titlesData: FlTitlesData(
                                      bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                      leftTitles: AxisTitles(
                                        sideTitles: SideTitles(
                                          showTitles: true,
                                          reservedSize: 100,
                                          getTitlesWidget: (value, meta) {
                                            final index = value.toInt();
                                            if (index < 0 || index >= cityNames.length) return const Text('');
                                            return Text(cityNames[index], style: const TextStyle(fontSize: 12));
                                          },
                                        ),
                                      ),
                                      rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40)),
                                    ),
                                    gridData: FlGridData(show: true, drawVerticalLine: false),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Категории сотрудников
                  Card(
                    elevation: 6,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Категории сотрудников', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                              IconButton(
                                icon: const Icon(Icons.download),
                                onPressed: () => _exportChartToPng(_pieCategoryKey, 'employee_categories'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          RepaintBoundary(
                            key: _pieCategoryKey,
                            child: Container(
                              color: Colors.white,
                              child: SizedBox(
                                height: 240,
                                child: PieChart(
                                  PieChartData(
                                    sections: employeeCategories,
                                    centerSpaceRadius: 50,
                                    sectionsSpace: 4,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }

  Widget _buildMetricCard(String title, String value, Color color, IconData icon) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 40, color: color),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: color),
            ),
            const SizedBox(height: 4),
            Text(title, style: const TextStyle(fontSize: 14, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}