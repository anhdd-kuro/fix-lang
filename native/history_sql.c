// The schema, filters, parameters and projections live in Blood. Only bind
// values, run a statement and copy its scalar JSON result across the ABI here.
#include <limits.h>
#include <stdint.h>
#include <sqlite3.h>
#include <stdlib.h>
#include <string.h>

int64_t fixlang_sql_run(const char *path, size_t path_len,
                        const char *sql, size_t sql_len,
                        const char *param, size_t param_len,
                        int32_t write, uint8_t *out, size_t capacity) {
    if (!path_len || path_len > INT_MAX || memchr(path, 0, path_len) ||
        !sql_len || sql_len > INT_MAX || param_len > INT_MAX) return -1;
    char *name = malloc(path_len + 1);
    if (!name) return -1;
    memcpy(name, path, path_len);
    name[path_len] = 0;
    sqlite3 *db = NULL;
    sqlite3_stmt *statement = NULL;
    int flags = write ? SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE : SQLITE_OPEN_READONLY;
    int rc = sqlite3_open_v2(name, &db, flags | SQLITE_OPEN_NOFOLLOW | SQLITE_OPEN_URI, NULL);
    free(name);
    int64_t result = -1;
    if (rc != SQLITE_OK) goto done;
    sqlite3_busy_timeout(db, 1500);
    sqlite3_db_config(db, SQLITE_DBCONFIG_TRUSTED_SCHEMA, 0, NULL);
    const char *end = sql + sql_len;
    while (sql < end) {
        const char *tail = NULL;
        if (sqlite3_prepare_v2(db, sql, (int)(end - sql), &statement, &tail) != SQLITE_OK) goto done;
        sql = tail;
        if (!statement) break;
        if (sqlite3_bind_parameter_count(statement) &&
            sqlite3_bind_text(statement, 1, param, (int)param_len, SQLITE_STATIC) != SQLITE_OK) goto done;
        rc = sqlite3_step(statement);
        if (rc == SQLITE_ROW && !write) {
            const unsigned char *text = sqlite3_column_text(statement, 0);
            if (!text) goto done;
            int bytes = sqlite3_column_bytes(statement, 0);
            if (bytes > 0 && (size_t)bytes <= capacity) memcpy(out, text, (size_t)bytes);
            result = bytes;
            goto done;
        }
        if (rc != SQLITE_DONE) goto done;
        sqlite3_finalize(statement);
        statement = NULL;
    }
    if (write) result = 0;
done:
    sqlite3_finalize(statement);
    sqlite3_close(db);
    return result;
}
