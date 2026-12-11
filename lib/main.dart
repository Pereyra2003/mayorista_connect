import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'domain/bodega_model.dart';
import 'presentation/pedido_screen.dart';
import 'presentation/login_screen.dart';
import 'presentation/historial_screen.dart';
import 'data/pedido_repository.dart';
import 'data/bodega_repository.dart';
import 'data/notification_service.dart';
import 'core/services/background_sync_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

// Notificador global para persistir y reaccionar al cambio de tema (Oscuro/Claro)
final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.light);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  if (!kIsWeb) {
    try {
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint('Firebase ya inicializado o error: $e');
    }
  }

  // Inicialización de servicios asíncronos vitales
  await NotificationService.instance.initialize();
  await BackgroundSyncService.instance.initialize();
  
  final prefs = await SharedPreferences.getInstance();
  final bool isDark = prefs.getBool('tema_oscuro') ?? false;
  themeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;

  runApp(const MayoristaConnectApp());
}

class MayoristaConnectApp extends StatelessWidget {
  const MayoristaConnectApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, ThemeMode currentMode, child) {
        return MaterialApp(
          title: 'MayoristaConnect Piura',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0D47A1),
              primary: const Color(0xFF0D47A1),
            ),
            useMaterial3: true,
          ),
          darkTheme: ThemeData.dark().copyWith(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0D47A1),
              primary: const Color(0xFF0D47A1),
              brightness: Brightness.dark,
            ),
          ),
          themeMode: currentMode,
          home: const LoginScreen(),
        );
      },
    );
  }
}

class DashboardPreventaScreen extends StatefulWidget {
  const DashboardPreventaScreen({super.key});

  @override
  State<DashboardPreventaScreen> createState() => _DashboardPreventaScreenState();
}

class _DashboardPreventaScreenState extends State<DashboardPreventaScreen> {
  int _pendientes = 0;
  bool _isOnline = false;
  bool _isLoading = true;
  List<Bodega> _bodegasRuta = [];
  String _nombreUsuario = 'Preventista';

  @override
  void initState() {
    super.initState();
    _cargarDatos();
  }

  Future<void> _cargarDatos() async {
    final prefs = await SharedPreferences.getInstance();
    final nombrePrefs = prefs.getString('usuario_nombre') ?? 'Preventista';
    
    final pendientes = await PedidoRepository.instance.obtenerCantidadPendientes();
    final bodegas = await BodegaRepository.instance.obtenerBodegas();
    
    if (mounted) {
      setState(() {
        _nombreUsuario = nombrePrefs;
        _pendientes = pendientes;
        _bodegasRuta = bodegas;
        _isLoading = false;
      });
    }
  }

  Future<void> _sincronizar() async {
    if (_pendientes == 0) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sincronizando con Servidor...')),
    );

    // Repositorio asíncrono para subir información al Cloud/Firestore simulado
    await PedidoRepository.instance.sincronizarPedidosPendientes();

    // Emisión de notificación Push local al completar
    await NotificationService.instance.mostrarNotificacion(
      'Sincronización Exitosa',
      '$_pendientes pedidos reservados en el almacén central.',
    );

    // Verificación obligatoria para linter (use_build_context_synchronously)
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Sincronización completada exitosamente.'),
        backgroundColor: Colors.green,
      ),
    );
    _cargarDatos();
  }

  Future<void> _cerrarSesion() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('usuario_rol');
    await prefs.remove('usuario_nombre');
    
    if (!mounted) return;
    
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  void _alternarTema() async {
    final prefs = await SharedPreferences.getInstance();
    final isDark = themeNotifier.value == ThemeMode.dark;
    await prefs.setBool('tema_oscuro', !isDark);
    themeNotifier.value = !isDark ? ThemeMode.dark : ThemeMode.light;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('MayoristaConnect Piura', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text('Bienvenido(a), $_nombreUsuario', style: const TextStyle(fontSize: 12)),
          ],
        ),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        actions: [
          // Botón extra de simulación requerida por rúbrica
          IconButton(
            icon: const Icon(Icons.notifications_active),
            tooltip: 'Probar Notificación Push',
            onPressed: () {
              NotificationService.instance.mostrarNotificacion(
                'Alerta de Sistema',
                'Esta es una notificación de prueba Push Local.',
              );
            },
          ),
          // 1. Conmutador de Red
          IconButton(
            icon: Icon(_isOnline ? Icons.cloud_done : Icons.cloud_off),
            tooltip: 'Alternar Conexión',
            onPressed: () {
              setState(() {
                _isOnline = !_isOnline;
              });
            },
          ),
          // 2. Conmutador de Tema
          IconButton(
            icon: Icon(themeNotifier.value == ThemeMode.dark ? Icons.dark_mode : Icons.light_mode),
            tooltip: 'Alternar Tema',
            onPressed: _alternarTema,
          ),
          // 3. Historial con Badge de Pendientes
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.receipt_long),
                tooltip: 'Historial de Pedidos',
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const HistorialScreen()),
                  );
                  _cargarDatos(); // Recargar al volver
                },
              ),
              if (_pendientes > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 16,
                      minHeight: 16,
                    ),
                    child: Text(
                      '$_pendientes',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
          // 4. Cerrar Sesión
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Cerrar Sesión',
            onPressed: _cerrarSesion,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Banner Visual Offline Activo
                  if (!_isOnline)
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade100,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.shade700),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.wifi_off, color: Colors.orange, size: 20),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Modo Offline Activo: Los pedidos se guardarán localmente.',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black87),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Tarjeta Superior de KPIs y Acción Rápida
                  Card(
                    elevation: 3,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    margin: const EdgeInsets.only(bottom: 20),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Bodegas en Ruta', style: TextStyle(color: Colors.grey.shade600, fontSize: 12, fontWeight: FontWeight.bold)),
                              Text('${_bodegasRuta.length}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 22)),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Pendientes (Local)', style: TextStyle(color: Colors.grey.shade600, fontSize: 12, fontWeight: FontWeight.bold)),
                              Text(
                                '$_pendientes',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 22,
                                  color: _pendientes > 0 ? Colors.red : Colors.green,
                                ),
                              ),
                            ],
                          ),
                          ElevatedButton.icon(
                            onPressed: _pendientes > 0 && _isOnline ? _sincronizar : null,
                            icon: const Icon(Icons.sync),
                            label: const Text('Sync'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0D47A1),
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: Colors.grey.shade300,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const Text('Cartera de Clientes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),

                  // Listado Dinámico de Bodegas usando BodegaRepository
                  Expanded(
                    child: ListView.builder(
                      itemCount: _bodegasRuta.length,
                      itemBuilder: (context, index) {
                        final bodega = _bodegasRuta[index];
                        return Card(
                          elevation: 2,
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => PedidoScreen(bodega: bodega)),
                              );
                              _cargarDatos();
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${bodega.nombre} (${bodega.ruc})',
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: bodega.tieneCreditoCritico ? Colors.red.shade50 : Colors.green.shade50,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                            color: bodega.tieneCreditoCritico ? Colors.red : Colors.green,
                                          ),
                                        ),
                                        child: Text(
                                          bodega.tieneCreditoCritico ? 'Crédito Crítico' : 'Al día',
                                          style: TextStyle(
                                            color: bodega.tieneCreditoCritico ? Colors.red.shade800 : Colors.green.shade800,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(bodega.direccion, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                                  const Divider(height: 20),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('Línea: S/ ${bodega.limiteCredito.toStringAsFixed(2)}', style: const TextStyle(fontSize: 13)),
                                      Text(
                                        'Disponible: S/ ${bodega.creditoDisponible.toStringAsFixed(2)}',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: bodega.tieneCreditoCritico ? Colors.red : Colors.black87,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _bodegasRuta.isEmpty ? null : _mostrarSelectorBodegas,
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('Tomar Pedido'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
      ),
    );
  }

  void _mostrarSelectorBodegas() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: Text('Seleccione una Bodega', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                itemCount: _bodegasRuta.length,
                itemBuilder: (ctx, i) {
                  final bodega = _bodegasRuta[i];
                  return ListTile(
                    leading: const Icon(Icons.storefront, color: Color(0xFF0D47A1)),
                    title: Text(bodega.nombre, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(bodega.ruc),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => PedidoScreen(bodega: bodega)),
                      );
                      // Refrescar saldos de bodegas y conteo de pedidos al cerrar
                      _cargarDatos();
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
