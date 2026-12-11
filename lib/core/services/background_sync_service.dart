import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../data/database_helper.dart';
import '../../data/notification_service.dart';
import 'platform_gateways.dart';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task == "sync_task") {
      try {
        await Firebase.initializeApp();
        final db = DatabaseHelper.instance;
        final pedidos = await db.obtenerPedidos();
        final pendientes = pedidos.where((p) => p['sincronizado'] == 0).toList();
        
        if (pendientes.isNotEmpty) {
          final firestore = FirebaseFirestore.instance;
          for (var pedido in pendientes) {
            await firestore.collection('pedidos_venta').add(pedido);
          }
          await db.marcarComoSincronizados();
          
          await NotificationService.instance.initialize();
          await NotificationService.instance.mostrarNotificacion(
            'Sincronización Completada (Background)',
            '${pendientes.length} pedidos enviados a Firestore en segundo plano.',
          );
        }
        return true;
      } catch (e) {
        debugPrint('Error en background sync: $e');
        return false;
      }
    }
    return true;
  });
}

class BackgroundSyncService implements BackgroundSyncGateway {
  static final BackgroundSyncService instance = BackgroundSyncService._init();
  BackgroundSyncService._init();

  @override
  Future<void> initialize() async {
    if (!kIsWeb) {
      await Workmanager().initialize(
        callbackDispatcher,
      );
    }
  }

  @override
  void scheduleOfflineSyncTask() {
    if (!kIsWeb) {
      Workmanager().registerOneOffTask(
        DateTime.now().millisecondsSinceEpoch.toString(),
        "sync_task",
        constraints: Constraints(
          networkType: NetworkType.connected, // Solo ejecuta si hay internet
        ),
      );
    }
  }
}
