#pragma once

#ifndef LOG_FILE // the tests use a different path
#define LOG_FILE "/var/tmp/dev.alass.airpods.log"
#endif

// Write a line to the system log and to LOG_FILE. iOS 6 does not keep its system log.
void Log(const char *format, ...) __attribute__((format(printf, 1, 2)));
