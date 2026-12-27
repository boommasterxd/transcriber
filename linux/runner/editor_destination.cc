#include "editor.h"

#include "editor_field.h"
#include "editor_focus.h"
#include "editor_window.h"

G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiAccessible, g_object_unref)
G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiComponent, g_object_unref)

namespace {
bool MayLeave(AtspiAccessible* object, AtspiAccessible* origin,
              int origin_length) {
  // Never move the focus away from a protected field or an active selection.
  const auto role = atspi_accessible_get_role(object, nullptr);
  if (role == ATSPI_ROLE_PUSH_BUTTON || role == ATSPI_ROLE_TOGGLE_BUTTON ||
      role == ATSPI_ROLE_CHECK_BOX)
    return true;
  field::Position position;
  if (!field::ReadPosition(object, &position) || position.Selected() ||
      position.proxy)
    return false;
  // GTK entries can select the entire value when grabbed. Keep a usable
  // second caret instead of turning it into an unsafe selection at origin.
  const auto toolkit = field::Toolkit(origin);
  return !origin_length || (toolkit != "gtk" && toolkit != "GTK") ||
         field::HasState(origin, ATSPI_STATE_MULTI_LINE);
}
}  // namespace

void Editor::ForgetOrigin() {
  g_clear_object(&origin_);
  g_clear_object(&origin_window_);
  origin_id_.clear();
  origin_position_ = {};
}

// AT-SPI can deliver a queued blur and return during the stop query.
// Only recheck the original control, never follow a late switch elsewhere.
std::string Editor::RecheckOrigin(const std::string& original) {
  if (!origin_ || !origin_window_ || origin_ != focused_ ||
      origin_window_ != window_ || original != origin_id_)
    return {};
  const auto epoch = focus_epoch_;
  g_autoptr(AtspiAccessible) origin = nullptr;
  g_autoptr(AtspiAccessible) frame = nullptr;
  g_set_object(&origin, origin_);
  g_set_object(&frame, origin_window_);
  if (!field::ConfirmsFocus(frame, origin) || epoch != focus_epoch_ ||
      original != origin_id_ || frame != window_)
    return {};
  return Bind(origin);
}

std::string Editor::Prepare(const std::string& original) {
  unsupported_selection_ = false;
  if (original != origin_id_ || (target_ && original != session_)) return {};
  const auto epoch = focus_epoch_;
  // Monaco and nested web editors may hide the precise selection.
  // Only an explicit stop or confirmation may bind them for paste.
  if (!position_.proxy && Validate(original)) return original;
  if (epoch != focus_epoch_) return RecheckOrigin(original);
  Clear();
  g_autoptr(AtspiAccessible) current = Resolve();
  if (!current || epoch != focus_epoch_) return RecheckOrigin(original);
  g_autoptr(AtspiAccessible) origin = nullptr;
  g_autoptr(AtspiAccessible) frame = nullptr;
  g_set_object(&origin, origin_);
  g_set_object(&frame, origin_window_);
  if (!origin || current == origin || !frame || frame != window_ ||
      !MayLeave(current, origin, origin_position_.length) ||
      !field::CanReturn(origin, frame, origin_position_)) {
    return epoch == focus_epoch_ ? Bind(current) : std::string();
  }
  const auto return_to_origin = [&]() -> std::string {
    g_autoptr(AtspiComponent) component =
        atspi_accessible_get_component_iface(origin);
    if (epoch != focus_epoch_ || original != origin_id_ ||
        !field::ConfirmsFocus(frame, current) || epoch != focus_epoch_)
      return {};
    if (!component || !atspi_component_grab_focus(component, nullptr)) {
      return epoch == focus_epoch_ ? Bind(current) : std::string();
    }
    // Read back the same object, position and active window after the request.
    if (!field::ConfirmsFocus(frame, origin) || original != origin_id_ ||
        frame != window_ || (focused_ && focused_ != origin && focused_ != current))
      return {};
    Focus(origin);
    const auto id = Bind(origin);
    if (position_ == origin_position_) return id;
    End(id);
    return {};
  };
  return return_to_origin();
}
