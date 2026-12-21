#pragma once

#include <gtk/gtk.h>
#include <optional>
#include <string>
#include "field_point.h"
#include "pill_preview.h"

// The pill must not steal focus from the field being chosen or confirmed.
class PillPosition {
 public:
  static constexpr int kRadius = pill_layout::kBar / 2;
  PillPosition();
  ~PillPosition();
  GtkWidget* window() const { return window_; }
  void TrackSurface(GtkWidget* surface);
  static void TrackButton(GtkWidget* button);
  void Reveal(GtkWidget* surface, PillReveal frame);
  const PillReveal& reveal() const { return reveal_; }
  void Place(bool first);
  void Follow(std::optional<FieldPoint> point);
  void SetPreset(const std::string& preset);
  void Reset();

 private:
  void AttachGrip();
  void Update(int width, int height);
  void PlaceLayer(int x, int y, int height);
  void AlignPopup();
  GdkMonitor* FieldMonitor() const;
  GdkMonitor* FocusMonitor() const;
  void QueryOutput();
  void ClearOutput();
  void FollowMonitor(bool changed_focus);
  void UseMonitor(GdkMonitor* monitor, bool from_field);
  void Monitor();
  void ApplyPreset(int width, int height);
  static gboolean Press(GtkWidget*, GdkEventButton*, gpointer);
  static gboolean Drag(GtkWidget*, GdkEventMotion*, gpointer);

  GdkDisplay* display_ = nullptr;
  GtkWidget* window_ = nullptr;
  PillReveal reveal_;
  bool layered_ = false;
  bool custom_ = false;
  bool dragging_ = false;
  std::string preset_ = "bottomCenter";
  GdkRectangle area_{};
  std::optional<FieldPoint> field_;
  // The pending D-Bus callback owns the request, never the popup.
  struct OutputQuery {
    PillPosition* owner;
  };
  OutputQuery* query_ = nullptr;
  std::string output_;
  int x_ = 0;
  int y_ = 0;
  int grab_x_ = 0;
  int grab_y_ = 0;
};
