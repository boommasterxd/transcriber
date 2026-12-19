#include "overlay.h"

#include <algorithm>
#include <utility>

namespace {
void ReadFrame(PillFrame& frame, const Map& values) {
  const bool live = Flag(values, "live");
  frame.active = Flag(values, "active");
  frame.waiting = Flag(values, "waiting");
  frame.dismissible = Flag(values, "dismissible");
  frame.paused = Flag(values, "paused");
  frame.pending = Flag(values, "mainPending");
  frame.pause = Flag(values, "canPause");
  frame.processing = Flag(values, "processing");
  frame.seconds = static_cast<int>(Number(values, "seconds"));
  frame.level =
      live ? std::clamp(Read<double>(Field(values, "level")), 0., 1.) : 0.;
}

void Reveal(PillPainter& painter, bool was_waiting, bool caption,
            const std::wstring& status, double now) {
  auto& frame = painter.frame;
  const bool first = !caption && (frame.caption || frame.preview.empty());
  frame.caption = caption;
  if (first || (frame.waiting && (!was_waiting || status != frame.preview)))
    painter.motion.Reveal(now, painter.reduced);
}

void UpdateStatus(PillFrame& frame, const Map& values,
                  const std::wstring& status, bool activity) {
  // The dots and waveform already communicate normal recording progress.
  if (frame.caption) {
    if (activity && !frame.waiting)
      frame.preview.clear();
    else
      frame.preview = status;
  }
  if (frame.waiting)
    frame.progress = Wide(Text(values, "hint"));
  else if (frame.processing && !frame.caption && !activity)
    frame.progress = status;
  else
    frame.progress.clear();
}

}  // namespace

void Overlay::ReadPreview(const Map& values, bool align, double now,
                          const std::wstring& status) {
  auto& frame = painter_.frame;
  const bool was_waiting = frame.waiting;
  ReadFrame(frame, values);
  const bool notice = Flag(values, "notice");
  const bool activity = Flag(values, "activity");
  const auto draft = Text(values, "preview");
  const bool gap = !align && frame.active && Flag(values, "live") &&
                   activity && !notice && !frame.waiting && draft.empty();
  const bool hold = painter_.preview.HoldDraft(gap, now, painter_.reduced);
  const bool caption = notice || (draft.empty() && !hold);
  if (align)
    painter_.motion.Reset();
  else if (caption != frame.caption || (was_waiting && !frame.waiting))
    painter_.motion.ResetLine();
  // Compare with the last visible text before committing this revision.
  Reveal(painter_, was_waiting, caption, status, now);
  if (!caption && !hold) frame.preview = Wide(draft);
  UpdateStatus(frame, values, status, activity);
}

void Overlay::Describe(const std::wstring& status) {
  const auto& frame = painter_.frame;
  auto description = status;
  if (!frame.preview.empty() && frame.preview != status)
    description += L"\n" + frame.preview;
  if (frame.waiting) {
    if (!frame.progress.empty()) description += L"\n" + frame.progress;
    description += L"\n" + std::to_wstring(frame.seconds / 60) +
                   (frame.seconds % 60 < 10 ? L":0" : L":") +
                   std::to_wstring(frame.seconds % 60);
  }
  accessibility_.Update(window_, std::move(description));
}
