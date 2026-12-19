#pragma once

#include <flutter_linux/flutter_linux.h>

#include <string>

inline FlValue* Field(FlValue* map, const char* name) {
  return map && fl_value_get_type(map) == FL_VALUE_TYPE_MAP
             ? fl_value_lookup_string(map, name)
             : nullptr;
}

inline const char* StringValue(FlValue* value) {
  return value && fl_value_get_type(value) == FL_VALUE_TYPE_STRING
             ? fl_value_get_string(value)
             : "";
}

inline const char* Label(FlValue* map, const char* name) {
  return StringValue(Field(map, name));
}

inline bool Flag(FlValue* map, const char* name) {
  auto* value = Field(map, name);
  return value && fl_value_get_type(value) == FL_VALUE_TYPE_BOOL &&
         fl_value_get_bool(value);
}

inline gint64 Number(FlValue* map, const char* name) {
  auto* value = Field(map, name);
  return value && fl_value_get_type(value) == FL_VALUE_TYPE_INT
             ? fl_value_get_int(value)
             : 0;
}

inline double Decimal(FlValue* map, const char* name) {
  auto* value = Field(map, name);
  return value && fl_value_get_type(value) == FL_VALUE_TYPE_FLOAT
             ? fl_value_get_float(value)
             : 0;
}

inline void Success(FlMethodCall* call, FlValue* value = nullptr) {
  fl_method_call_respond_success(call, value, nullptr);
}

inline void Failure(FlMethodCall* call, const char* code) {
  fl_method_call_respond_error(call, code, nullptr, nullptr, nullptr);
}
