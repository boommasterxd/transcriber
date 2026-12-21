#include "pcm_input.h"

#include <gst/app/gstappsink.h>

#include <mutex>
#include <vector>

#include "channel_values.h"

struct PcmInput::Stream {
  // Only stop may overlap an outstanding read. Flags stay on the platform
  // thread. Capture changes and pulls run on workers.
  bool pending = false;
  bool reading = false;
  bool closing = false;
  std::mutex teardown;
  GstElement* pipeline = nullptr;
  GstAppSink* sink = nullptr;
  GstBus* bus = nullptr;
  gint64 deadline = 0;
  size_t packet_bytes = 0;
  bool awaiting_sample = false;

  ~Stream() { Stop(); }

  bool Start(gint64 rate) {
    if (pipeline || (rate != 16000 && rate != 24000)) return false;
    if (!gst_init_check(nullptr, nullptr, nullptr)) return false;
    // Ask for 2 ms fragments at startup. Keep about 320 ms of sink capacity
    // and send subsequent audio across the Flutter channel in 10 ms packets.
    packet_bytes = static_cast<size_t>(rate) * 2 / 100;
    awaiting_sample = true;
    const auto description =
        "pulsesrc client-name=Transcriber latency-time=2000 "
        "buffer-time=160000 "
        "! audioconvert ! audioresample ! "
        "audio/x-raw,format=S16LE,channels=1,rate=" +
        std::to_string(rate) +
        " ! appsink name=pcm max-buffers=160 sync=false "
        "enable-last-sample=false";
    g_autoptr(GError) error = nullptr;
    pipeline = gst_parse_launch(description.c_str(), &error);
    if (!pipeline || error || !GST_IS_BIN(pipeline)) return false;
    sink = GST_APP_SINK(gst_bin_get_by_name(GST_BIN(pipeline), "pcm"));
    bus = gst_element_get_bus(pipeline);
    if (!sink || !bus ||
        gst_element_set_state(pipeline, GST_STATE_PLAYING) ==
            GST_STATE_CHANGE_FAILURE) {
      return false;
    }
    const auto result =
        gst_element_get_state(pipeline, nullptr, nullptr, 4 * GST_SECOND);
    deadline = g_get_monotonic_time() + 5 * G_TIME_SPAN_SECOND;
    return result == GST_STATE_CHANGE_SUCCESS ||
           result == GST_STATE_CHANGE_NO_PREROLL;
  }

  bool Read(std::vector<uint8_t>* data, bool starting) {
    g_autoptr(GstAppSink) source = nullptr;
    {
      std::lock_guard<std::mutex> lock(teardown);
      if (!sink) return false;
      auto failures =
          static_cast<GstMessageType>(GST_MESSAGE_ERROR | GST_MESSAGE_EOS);
      g_autoptr(GstMessage) error = gst_bus_pop_filtered(bus, failures);
      if (error) return false;
      // Keep the sink alive while Stop sets the pipeline to NULL. That
      // transition wakes a blocked pull without waiting for another packet.
      source = GST_APP_SINK(gst_object_ref(sink));
    }
    // PLAYING usually already has a sample. Never hold up start if it doesn't.
    data->reserve(packet_bytes);
    if (!Pull(source, data, starting ? 0 : 100 * GST_MSECOND)) return false;
    if (data->empty()) return true;
    // The first nonempty fragment may arrive after the initial poll.
    if (awaiting_sample) {
      awaiting_sample = false;
      return true;
    }
    // A device can negotiate a different fragment size. Bound the total
    // wait for the rest of the packet, not just each individual pull.
    const auto until = g_get_monotonic_time() + 9000;
    while (data->size() < packet_bytes) {
      const auto remaining = until - g_get_monotonic_time();
      if (remaining <= 0) break;
      const auto size = data->size();
      if (!Pull(source, data, remaining * GST_USECOND)) return false;
      if (data->size() == size) break;
    }
    return true;
  }

  bool Pull(GstAppSink* source, std::vector<uint8_t>* data, GstClockTime timeout) {
    g_autoptr(GstSample) sample = gst_app_sink_try_pull_sample(source, timeout);
    if (!sample)
      return !gst_app_sink_is_eos(source) && g_get_monotonic_time() < deadline;
    auto* buffer = gst_sample_get_buffer(sample);
    if (!buffer) return false;
    const auto size = gst_buffer_get_size(buffer);
    const auto offset = data->size();
    if (!size || size > 48000 - offset || size % 2) return false;
    data->resize(offset + size);
    deadline = g_get_monotonic_time() + 5 * G_TIME_SPAN_SECOND;
    return gst_buffer_extract(buffer, 0, data->data() + offset, size) == size;
  }

  void Stop() {
    std::lock_guard<std::mutex> lock(teardown);
    // PAUSED can leave the source open and deliver buffered speech on resume.
    // Tear down the source and open a fresh one for the next segment.
    if (pipeline) gst_element_set_state(pipeline, GST_STATE_NULL);
    gst_clear_object(&bus);
    gst_clear_object(&sink);
    gst_clear_object(&pipeline);
  }
};

struct PcmInput::Operation {
  std::shared_ptr<Stream> stream;
  std::string action;
  gint64 rate;
  std::vector<uint8_t> bytes;

  static void Run(GTask* task, gpointer, gpointer data, GCancellable*) {
    auto* self = static_cast<Operation*>(data);
    const bool success = self->Execute();
    if (!success || self->action == "stop") self->stream->Stop();
    g_task_return_boolean(task, success);
  }

  bool Execute() {
    if (action == "start")
      return stream->Start(rate) && stream->Read(&bytes, true);
    if (action == "read") return stream->Read(&bytes, false);
    return action == "stop";
  }

  static void Done(GObject* object, GAsyncResult* result, gpointer) {
    auto* task = G_TASK(result);
    auto* self = static_cast<Operation*>(g_task_get_task_data(task));
    if (self->action == "read")
      self->stream->reading = false;
    else
      self->stream->pending = false;
    if (self->stream->closing) return;
    auto* call = FL_METHOD_CALL(object);
    if (!g_task_propagate_boolean(task, nullptr))
      return Failure(call, "microphone");
    if (self->action == "stop") return Success(call);
    g_autoptr(FlValue) bytes =
        fl_value_new_uint8_list(self->bytes.data(), self->bytes.size());
    Success(call, bytes);
  }
};

PcmInput::PcmInput() : stream_(std::make_shared<Stream>()) {}

PcmInput::~PcmInput() { stream_->closing = true; }

void PcmInput::PrepareFactories() {
  // Resolve the plugin registry before the first shortcut. No pipeline,
  // audio device or recording is created until an explicit start.
  g_autoptr(GTask) task = g_task_new(nullptr, nullptr, nullptr, nullptr);
  g_task_run_in_thread(task, [](GTask* job, gpointer, gpointer, GCancellable*) {
    if (gst_init_check(nullptr, nullptr, nullptr)) {
      for (const char* name : {"pulsesrc", "audioconvert", "audioresample",
                               "appsink"}) {
        auto* factory = gst_element_factory_find(name);
        if (!factory) continue;
        auto* loaded = gst_plugin_feature_load(GST_PLUGIN_FEATURE(factory));
        if (loaded) gst_object_unref(loaded);
        gst_object_unref(factory);
      }
    }
    g_task_return_boolean(job, TRUE);
  });
}

void PcmInput::Call(FlMethodCall* call) {
  auto* args = fl_method_call_get_args(call);
  const std::string action = Label(args, "action");
  if (stream_->pending || (stream_->reading && action != "stop"))
    return Failure(call, "busy");
  if (action == "read")
    stream_->reading = true;
  else
    stream_->pending = true;
  auto* operation = new Operation{stream_, action, Number(args, "rate"), {}};
  g_autoptr(GTask) task = g_task_new(call, nullptr, Operation::Done, nullptr);
  g_task_set_task_data(task, operation, [](gpointer data) {
    delete static_cast<Operation*>(data);
  });
  g_task_run_in_thread(task, Operation::Run);
}
