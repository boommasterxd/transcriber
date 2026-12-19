#include "file_dialog.h"

#include "channel_values.h"

namespace {
void AddExtensions(GtkFileFilter* filter, FlValue* extensions) {
  if (!extensions || fl_value_get_type(extensions) != FL_VALUE_TYPE_LIST)
    return;
  for (size_t i = 0; i < fl_value_get_length(extensions); ++i) {
    const auto* ext = StringValue(fl_value_get_list_value(extensions, i));
    g_autofree char* upper = g_ascii_strup(ext, -1);
    gtk_file_filter_add_pattern(filter, (std::string("*.") + ext).c_str());
    gtk_file_filter_add_pattern(filter, (std::string("*.") + upper).c_str());
  }
}

void Respond(GtkNativeDialog* dialog, gint response, gpointer data) {
  auto* call = FL_METHOD_CALL(data);
  if (response == GTK_RESPONSE_ACCEPT) {
    g_autofree char* path =
        gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dialog));
    if (path && g_utf8_validate(path, -1, nullptr)) {
      g_autoptr(FlValue) result = fl_value_new_string(path);
      Success(call, result);
    } else {
      Failure(call, "file");
    }
  } else {
    Success(call);
  }
  gtk_native_dialog_destroy(dialog);
  g_object_unref(dialog);
}
}  // namespace

void ChooseFile(GtkWindow* parent, FlMethodCall* call, bool save) {
  FlValue* args = fl_method_call_get_args(call);
  auto* dialog = gtk_file_chooser_native_new(
      Label(args, "title"), parent,
      save ? GTK_FILE_CHOOSER_ACTION_SAVE : GTK_FILE_CHOOSER_ACTION_OPEN,
      nullptr, nullptr);
  auto* chooser = GTK_FILE_CHOOSER(dialog);
  auto* filter = gtk_file_filter_new();
  gtk_file_filter_set_name(filter, Label(args, save ? "type" : "title"));
  AddExtensions(filter, Field(args, "extensions"));
  if (save) {
    gtk_file_chooser_set_do_overwrite_confirmation(chooser, TRUE);
    gtk_file_chooser_set_current_name(chooser, Label(args, "name"));
  }
  gtk_file_chooser_add_filter(chooser, filter);
  gtk_native_dialog_set_modal(GTK_NATIVE_DIALOG(dialog), TRUE);
  g_object_set_data_full(G_OBJECT(dialog), "request", g_object_ref(call),
                         g_object_unref);
  g_signal_connect(dialog, "response", G_CALLBACK(Respond), call);
  gtk_native_dialog_show(GTK_NATIVE_DIALOG(dialog));
}
