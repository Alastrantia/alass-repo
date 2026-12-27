#pragma once

// Write a line to the system log.
void Log(const char *format, ...) __attribute__((format(printf, 1, 2)));
