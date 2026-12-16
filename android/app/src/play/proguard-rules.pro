# Google Play build only (added by play.gradle).
#
# MainActivity looks PlayTipsPlugin up by name, so nothing references it
# directly and R8 would strip it from the release bundle. Keep the class and
# its static register() entry point.
-keep class com.grooveforge.grooveforge.play.PlayTipsPlugin {
    public static void register(io.flutter.embedding.engine.FlutterEngine, android.app.Activity);
}
