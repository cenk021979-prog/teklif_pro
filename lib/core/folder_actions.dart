import 'folder_actions_stub.dart' if (dart.library.io) 'folder_actions_io.dart';

/// Windows klasör işlemleri (TP-020E). Eklenti yok: Gezgin ve Windows'un
/// yerleşik klasör seçme penceresi kullanılır. Web'de desteklenmez.
class FolderActions {
  static bool get supported => folderActionsSupported;

  /// Klasörü Windows Gezgini'nde açar.
  static Future<bool> open(String path) => openFolderImpl(path);

  /// Windows klasör seçme penceresi; vazgeçilirse null.
  static Future<String?> pick({String? initial}) => pickFolderImpl(initial);
}
