package mn.dollsmanga.mobile

import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val queue = messenger.makeBackgroundTaskQueue()
        val channel = MethodChannel(
            messenger, "novelle/admin/chapter_folder", StandardMethodCodec.INSTANCE, queue,
        )
        channel.setMethodCallHandler { call, result ->
            val tree = call.arguments as? String
            if (call.method != "copy" || tree == null) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                result.success(ChapterFolder(applicationContext).copy(Uri.parse(tree)))
            } catch (error: IllegalArgumentException) {
                result.error("invalid_folder", error.message, null)
            } catch (error: Exception) {
                result.error("unreadable_folder", "Could not read the chapter folder.", null)
            }
        }
    }
}
