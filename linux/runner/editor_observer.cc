#include <gdk/gdk.h>

#include <string_view>
#include <utility>

#include "editor.h"
#include "editor_discovery.h"
#include "editor_field.h"
#include "editor_focus.h"
#include "editor_window.h"

G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiAccessible, g_object_unref)

namespace {
constexpr char kFocus[] = "object:state-changed:focused";
constexpr char kCaret[] = "object:text-caret-moved";
constexpr char kSelection[] = "object:text-selection-changed";
constexpr char kDeactivate[] = "window:deactivate";
constexpr char kActivate[] = "window:activate";
constexpr guint kBrowserWaitMs = 450;
constexpr guint kSettleMs = 75;

// A browser can announce the paragraph containing the caret, even though
// keyboard focus stays on its editor. Stop at the web document boundary.
bool FromEditor(AtspiAccessible* source, AtspiAccessible* target) {
  if (ATSPI_OBJECT(source)->app != ATSPI_OBJECT(target)->app) return false;
  g_autoptr(AtspiAccessible) node = nullptr;
  g_set_object(&node, source);
  for (int depth = 0; node && depth < 12; ++depth) {
    if (node == target) return true;
    const auto role = atspi_accessible_get_role(node, nullptr);
    if (role == ATSPI_ROLE_DOCUMENT_WEB || role == ATSPI_ROLE_FRAME)
      return false;
    auto* parent = atspi_accessible_get_parent(node, nullptr);
    g_object_unref(node);
    node = parent;
  }
  // The source disappeared or is too deeply nested to rule out a change.
  return true;
}
}  // namespace

void Editor::Listen(bool enabled) {
  if (enabled == (listener_ != nullptr)) return;
  ++focus_epoch_;
  if (!enabled) {
    CancelWait();
    if (check_) g_source_remove(std::exchange(check_, 0u));
    atspi_event_listener_deregister(listener_, kFocus, nullptr);
    atspi_event_listener_deregister(listener_, kCaret, nullptr);
    atspi_event_listener_deregister(listener_, kSelection, nullptr);
    atspi_event_listener_deregister(listener_, kDeactivate, nullptr);
    atspi_event_listener_deregister(listener_, kActivate, nullptr);
    g_clear_object(&listener_);
    g_clear_object(&focused_);
    g_clear_object(&window_);
    verified_ = false;
    if (locate_) locate_({});
    dismissed_ = false;
    ForgetOrigin();
    Lost();
    return;
  }
  // libatspi sets its initialized flag before it connects. If that first
  // connection fails, registering a listener on the next configure can abort
  // the process. Probe the shared bus first so a later attempt can recover.
  if (!atspi_get_a11y_bus()) return;
  if (!atspi_is_initialized() && atspi_init() != 0) return;
  field::SetTimeouts();
  listener_ = atspi_event_listener_new(Event, this, nullptr);
  if (!atspi_event_listener_register(listener_, kFocus, nullptr) ||
      !atspi_event_listener_register(listener_, kActivate, nullptr) ||
      !atspi_event_listener_register(listener_, kDeactivate, nullptr)) {
    Listen(false);
    return;
  }
  atspi_event_listener_register(listener_, kCaret, nullptr);
  atspi_event_listener_register(listener_, kSelection, nullptr);
  field::WatchDiscovery(G_OBJECT(listener_));
  if (automatic_) Schedule(true);
}

void Editor::Observe(bool automatic, bool visible) {
  if (automatic == automatic_ && visible == visible_) return;
  visible_ = visible;
  // Closing a pill explicitly must stick until the next focus change.
  dismissed_ = automatic && automatic_ && watching_ && !visible;
  automatic_ = automatic;
  watching_ = visible && verified_;
  Schedule(automatic && !visible);
}

bool Editor::WaitForFocus(std::function<void()> retry) {
  if (!loading_ || wait_ || !window_) return false;
  loading_ = false;
  retry_ = [this, epoch = focus_epoch_, retry = std::move(retry)] {
    if (epoch != focus_epoch_ || !listener_ || target_) return;
    g_autoptr(AtspiAccessible) window = nullptr;
    g_set_object(&window, window_);
    if (field::ActiveWindow(window) && epoch == focus_epoch_ &&
        window == window_)
      retry();
  };
  // Large documents can take several hundred milliseconds to expose their
  // fields. The first field signal brings this one-shot deadline forward.
  wait_ = g_timeout_add(
      focused_ ? kSettleMs : kBrowserWaitMs,
      [](gpointer data) -> gboolean {
        auto* self = static_cast<Editor*>(data);
        self->wait_ = 0;
        auto retry = std::exchange(self->retry_, {});
        retry();
        return G_SOURCE_REMOVE;
      },
      this);
  return true;
}

void Editor::CancelWait() {
  loading_ = false;
  if (wait_) g_source_remove(std::exchange(wait_, 0u));
  retry_ = {};
}

void Editor::FieldSignal(AtspiAccessible* object, bool leaving) {
  if (!wait_ || !window_ ||
      ATSPI_OBJECT(object)->app != ATSPI_OBJECT(window_)->app)
    return;
  if (leaving) return CancelWait();
  auto* source = g_main_context_find_source_by_id(nullptr, wait_);
  const auto ready = g_get_monotonic_time() + kSettleMs * 1000;
  if (source && ready < g_source_get_ready_time(source))
    g_source_set_ready_time(source, ready);
}

void Editor::Schedule(bool discover) {
  if (check_) g_source_remove(std::exchange(check_, 0u));
  if (!listener_ || (!focused_ && !discover)) return;
  if (!visible_ && (!automatic_ || dismissed_)) return;
  // Debounce transient focus during a window switch. Only an on-screen pill
  // needs a watchdog for editors disappearing without a final focus event.
  const guint settle = discover ? 150 : kSettleMs;
  check_ = g_timeout_add(
      watching_ ? 450 : settle,
      [](gpointer data) -> gboolean {
        auto* self = static_cast<Editor*>(data);
        self->check_ = 0;
        self->Check();
        return G_SOURCE_REMOVE;
      },
      this);
}

void Editor::Locate(AtspiAccessible* object) {
  if (!object || object != focused_) return;
  verified_ = true;
  if (!locate_) return;
  auto* display = gdk_display_get_default();
  if (!display || gdk_display_get_n_monitors(display) < 2) return;
  const auto epoch = focus_epoch_;
  g_autoptr(AtspiAccessible) frame = nullptr;
  g_set_object(&frame, window_);
  // Position is optional. Do not let a slow geometry provider block dictation.
  atspi_set_timeout(20, 20);
  const auto point = field::Center(object, frame);
  field::SetTimeouts();
  if (epoch == focus_epoch_ && object == focused_ && frame == window_)
    locate_(point);
}

void Editor::Check() {
  if (!watching_ || !verified_) {
    if (Waiting() || !CanStart()) return;
    if (automatic_ && presence_) presence_(true);
    if (visible_) {
      watching_ = true;
      Schedule();
    }
    return;
  }
  if (!focused_) return;
  g_autoptr(AtspiAccessible) object =
      static_cast<AtspiAccessible*>(g_object_ref(focused_));
  const auto epoch = focus_epoch_;
  const auto state = field::CheckFocus(object);
  if (epoch != focus_epoch_ || object != focused_) return;
  // One missing watchdog reply is not a blur. Retain only the pinned field
  // until the next tick. Prepare and Commit still require fresh evidence.
  const bool grace = state == field::FocusState::kUnavailable &&
                     object == target_ && !missed_check_;
  if (!grace && state != field::FocusState::kActive) return Focus(nullptr);
  missed_check_ = grace;
  if (!grace) Locate(object);
  Schedule();
}

void Editor::Focus(AtspiAccessible* object) {
  if (object == focused_) return;
  if (focused_) {
    ++focus_epoch_;
    CancelWait();
  }
  g_set_object(&focused_, object);
  verified_ = false;
  if (locate_) locate_({});
  Lost();
  if (watching_ && presence_) presence_(false);
  watching_ = false;
  dismissed_ = false;
  Schedule();
}

void Editor::Activated(AtspiAccessible* object) {
  if (window_ && window_ != object) {
    const auto epoch = focus_epoch_;
    g_autoptr(AtspiAccessible) previous = nullptr;
    g_set_object(&previous, window_);
    // A decoration event can immediately follow its client's activation.
    // AT-SPI may dispatch a real focus change during identification.
    if (field::DecorationOf(object, previous) || epoch != focus_epoch_ ||
        previous != window_)
      return;
  }
  if (reactivation_ && window_ == object)
    g_source_remove(std::exchange(reactivation_, 0u));
  if (window_ && window_ != object) {
    ++focus_epoch_;
    CancelWait();
    if (target_) Focus(nullptr);
  }
  g_set_object(&window_, object);
  if (focused_ && ATSPI_OBJECT(object)->app != ATSPI_OBJECT(focused_)->app)
    Focus(nullptr);
  if ((automatic_ || visible_) && !watching_) Schedule(true);
}

void Editor::Deactivated(AtspiAccessible* object) {
  // Even within one application a previous window can deactivate after the
  // new window and its field have already been confirmed.
  if (window_ && window_ != object) return;
  if (window_ == object) {
    if (dismiss_notice_) std::exchange(dismiss_notice_, nullptr)();
    ++focus_epoch_;
    CancelWait();
    // Connecting a portal keyboard can briefly deactivate and reactivate
    // the same browser frame. Keep the pinned target for this one pair.
    // Validation fails during the gap. A field change still revokes it.
    if (std::exchange(opening_keyboard_, false) && target_ == focused_ &&
        target_) {
      reactivation_ = g_timeout_add(
          kSettleMs,
          [](gpointer data) -> gboolean {
            auto* self = static_cast<Editor*>(data);
            self->reactivation_ = 0;
            g_clear_object(&self->window_);
            self->Focus(nullptr);
            return G_SOURCE_REMOVE;
          },
          this);
      return;
    }
    g_clear_object(&window_);
  }
  if (focused_ && ATSPI_OBJECT(object)->app == ATSPI_OBJECT(focused_)->app)
    Focus(nullptr);
}

void Editor::PositionChanged(AtspiAccessible* object) {
  // Offset comparisons cannot detect movement within one placeholder.
  // During recording a new destination can still be chosen at stop.
  if (!target_ || !position_.proxy || session_ == origin_id_) return;
  const auto id = session_;
  if (FromEditor(object, target_) && id == session_) Lost();
}

void Editor::CaretMoved(AtspiAccessible* object) {
  // Clicking back into the same field can move only its caret.
  if (object == focused_ && dismiss_notice_)
    std::exchange(dismiss_notice_, nullptr)();
  if (target_) return PositionChanged(object);
  if (object != focused_) return DiscoverFromCaret(object);
  if ((automatic_ || visible_) && !watching_) Schedule();
}

void Editor::DiscoverFromCaret(AtspiAccessible* object) {
  // A listener can join after the field received focus. Never let a caret
  // update from an inactive document retarget an ongoing take.
  const auto epoch = focus_epoch_;
  auto* previous = focused_;
  if (!MissingAccessibility()) return;
  if (field::Toolkit(object) == "Chromium") {
    if ((automatic_ || visible_) && !watching_) Schedule(true);
    return;
  }
  if (field::CheckFocus(object) == field::FocusState::kActive &&
      epoch == focus_epoch_ && !target_ && focused_ == previous)
    Focus(object);
}

void Editor::Event(AtspiEvent* event, gpointer data) {
  auto* self = static_cast<Editor*>(data);
  const std::string_view type(event->type);
  if (type.find(kActivate) == 0) {
    self->Activated(event->source);
  } else if (type.find(kDeactivate) == 0) {
    self->Deactivated(event->source);
  } else if (type.find(kCaret) == 0) {
    self->FieldSignal(event->source, false);
    self->CaretMoved(event->source);
  } else if (type.find(kSelection) == 0) {
    self->PositionChanged(event->source);
  } else {
    self->FieldSignal(event->source, !event->detail1);
    if (event->detail1)
      self->Focus(event->source);
    else if (event->source == self->focused_)
      self->Focus(nullptr);
  }
  g_boxed_free(ATSPI_TYPE_EVENT, event);
}

bool Editor::MissingAccessibility() const {
  if (!listener_ || !focused_) return true;
  g_autoptr(AtspiAccessible) current = nullptr;
  g_set_object(&current, focused_);
  return atspi_accessible_get_role(current, nullptr) ==
             ATSPI_ROLE_DOCUMENT_WEB &&
         field::Toolkit(current) == "Chromium";
}
