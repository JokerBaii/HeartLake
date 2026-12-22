#pragma once

#include <cstdint>
#include <drogon/orm/Result.h>
#include <drogon/orm/Row.h>
#include <drogon/orm/Field.h>
#include <string>

namespace heartlake::utils {

inline int extractWindowTotal(const drogon::orm::Result &rows,
                              const std::string &column = "total_count") {
  return rows.empty() || rows[0][column].isNull() ? 0
                                                  : rows[0][column].as<int>();
}

constexpr std::int64_t paginationOffset(int page, int pageSize) {
  return (static_cast<std::int64_t>(page) - 1) * pageSize;
}

} // namespace heartlake::utils
