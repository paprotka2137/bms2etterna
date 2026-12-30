#ifndef RAGE_EXCEPTION_H
#define RAGE_EXCEPTION_H

#include "config.hpp"
#include <string>

/**
 * @brief Namespace for throwing fatal errors.
 *
 * The original documentation stated this was a class for some reason. */
namespace RageException {
void NORETURN
Throw(const char* fmt, ...) PRINTF(1, 2);
void
SetCleanupHandler(void (*pHandler)(const std::string& sError));

/** @brief While one of these exists, a fatal error in this thread (Throw, a
 * failed ASSERT, FAIL_M) is thrown as a std::runtime_error instead of closing
 * the game.
 *
 * It's for reading files that anyone can have made, such as songs: whoever
 * makes one catches the exception and does without the file. */
class RecoverableScope
{
  public:
	RecoverableScope();
	~RecoverableScope();
	RecoverableScope(const RecoverableScope&) = delete;
	RecoverableScope& operator=(const RecoverableScope&) = delete;
};
/** @brief Throws reason if this thread is in a RecoverableScope. */
void
ThrowIfRecoverable(const std::string& reason);
}

#endif
