#include "my_application.h"

#include <cstdlib>
#include <cstring>
#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  gboolean start_in_background;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  g_printerr("zuoyetie: first frame\n");
  if (!self->start_in_background) {
    gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
  }
}

// GTK monitor work areas include late panel reservations and use logical pixels.
static gboolean fit_workarea(gpointer data) {
  GtkWindow* window = GTK_WINDOW(data);
  GtkWidget* widget = GTK_WIDGET(window);
  GdkWindow* surface = gtk_widget_get_window(widget);
  if (!surface || !gtk_widget_get_mapped(widget) ||
      (gdk_window_get_state(surface) & GDK_WINDOW_STATE_FULLSCREEN)) return G_SOURCE_CONTINUE;
  GdkMonitor* monitor = gdk_display_get_monitor_at_window(gtk_widget_get_display(widget), surface);
  if (!monitor) return G_SOURCE_CONTINUE;
  GdkRectangle area;
  gdk_monitor_get_workarea(monitor, &area);
  if (area.width < 320 || area.height < 200) return G_SOURCE_CONTINUE;
  gint w, h, x, y;
  gtk_window_get_size(window, &w, &h);
  gtk_window_get_position(window, &x, &y);
  const bool maximized = gtk_window_is_maximized(window);
  if (w > area.width + 2 || h > area.height + 2 ||
      x + w <= area.x || y + h <= area.y ||
      x >= area.x + area.width || y >= area.y + area.height) {
    if (maximized) gtk_window_unmaximize(window);
    gtk_window_move(window, area.x, area.y);
    gtk_window_resize(window, MIN(w,area.width), MIN(h,area.height));
    if (maximized) gtk_window_maximize(window);
  }
  return G_SOURCE_CONTINUE;
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  // Single-instance behavior: if a window already exists, raise and present it.
  GList* windows = gtk_application_get_windows(GTK_APPLICATION(application));
  if (windows != nullptr) {
    GtkWindow* existing = GTK_WINDOW(windows->data);
    gtk_widget_show(GTK_WIDGET(existing));
    gtk_window_present(existing);
    return;
  }

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  // Enable RGBA visual for crisp frameless/compact window borders on X11.
  GdkScreen* screen = gtk_window_get_screen(window);
  GdkVisual* visual = gdk_screen_get_rgba_visual(screen);
  if (g_strcmp0(g_getenv("ZUOYETIE_SAFE_MODE"), "1") != 0 &&
      visual != nullptr && gdk_screen_is_composited(screen)) {
    gtk_widget_set_visual(GTK_WIDGET(window), visual);
  }

  gtk_window_set_default_size(window, 1440, 900);
  const guint workarea_timer = g_timeout_add_seconds(2, fit_workarea, window);
  g_signal_connect(window, "destroy", G_CALLBACK(+[](GtkWidget*, gpointer id) {
    g_source_remove(GPOINTER_TO_UINT(id));
  }), GUINT_TO_POINTER(workarea_timer));
  gtk_window_set_title(window, "作业帖");

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  // Default to Skia on Linux so software-rendered classroom displays (e.g.
  // Mesa llvmpipe / SwiftShader / legacy iGPUs) avoid Impeller CPU slowdowns
  // (Flutter issue #196193). Set ZUOYETIE_IMPELLER=1 to opt into Impeller.
  const char* impeller_env = g_getenv("ZUOYETIE_IMPELLER");
  gboolean enable_impeller =
      (impeller_env != nullptr && std::strcmp(impeller_env, "1") == 0)
          ? TRUE
          : FALSE;
  fl_dart_project_set_enable_impeller(project, enable_impeller);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  gdk_rgba_parse(&background_color, "#f5fbf4");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders the first frame (unless --background).
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  self->start_in_background = FALSE;
  // A tray-free recovery window must remain reachable after login.
  if (g_strcmp0(g_getenv("ZUOYETIE_SAFE_MODE"), "1") != 0 &&
      self->dart_entrypoint_arguments != nullptr) {
    for (int i = 0; self->dart_entrypoint_arguments[i] != nullptr; ++i) {
      if (std::strcmp(self->dart_entrypoint_arguments[i], "--background") ==
          0) {
        self->start_in_background = TRUE;
        break;
      }
    }
  }

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_FLAGS_NONE, nullptr));
}
