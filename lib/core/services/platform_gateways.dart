abstract class PushNotificationGateway {
  Future<void> initialize();
  Future<void> mostrarNotificacion(String title, String body);
  Future<void> subscribeToRoleTopic(String rol);
}

abstract class BackgroundSyncGateway {
  Future<void> initialize();
  void scheduleOfflineSyncTask();
}
