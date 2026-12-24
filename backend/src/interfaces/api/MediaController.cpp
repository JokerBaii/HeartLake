#include "utils/StringUtils.h"
#include "interfaces/api/MediaController.h"

#include "utils/IdGenerator.h"
#include "utils/ResponseUtil.h"
#include "utils/Validator.h"

#include <drogon/MultiPart.h>

#include <array>
#include <chrono>
#include <cstdlib>
#include <filesystem>
#include <regex>
#include <string_view>

using namespace heartlake::controllers;
using namespace heartlake::utils;

namespace {

constexpr size_t kMaxImageBytes = 5 * 1024 * 1024;
constexpr size_t kMaxAudioBytes = 20 * 1024 * 1024;
constexpr size_t kMaxVideoBytes = 50 * 1024 * 1024;

std::string toLowerAscii(std::string value) {
  std::transform(value.begin(), value.end(), value.begin(),
                 [](unsigned char c) {
                   return static_cast<char>(std::tolower(c));
                 });
  return value;
}

bool isSafePathComponent(const std::string &value) {
  static const std::regex pattern(R"(^[A-Za-z0-9._-]{1,128}$)");
  return std::regex_match(value, pattern);
}

std::string extractFileExtension(const std::string &filename) {
  const auto dotPos = filename.rfind('.');
  if (dotPos == std::string::npos || dotPos + 1 >= filename.size()) {
    return "";
  }
  return toLowerAscii(filename.substr(dotPos + 1));
}

std::string inferCategory(const std::string &extension) {
  static const std::array<std::string_view, 5> imageExts = {"jpg", "jpeg",
                                                             "png", "webp",
                                                             "gif"};
  static const std::array<std::string_view, 4> audioExts = {"mp3", "wav",
                                                             "aac", "m4a"};
  static const std::array<std::string_view, 1> videoExts = {"mp4"};

  if (std::find(imageExts.begin(), imageExts.end(), extension) !=
      imageExts.end()) {
    return "images";
  }
  if (std::find(audioExts.begin(), audioExts.end(), extension) !=
      audioExts.end()) {
    return "audio";
  }
  if (std::find(videoExts.begin(), videoExts.end(), extension) !=
      videoExts.end()) {
    return "video";
  }
  return "";
}

std::string detectImageExtension(std::string_view bytes) {
  if (bytes.starts_with("\xff\xd8\xff")) return "jpg";
  if (bytes.starts_with("\x89PNG\r\n\x1a\n")) return "png";
  if (bytes.size() >= 12 && bytes.starts_with("RIFF") &&
      bytes.substr(8, 4) == "WEBP")
    return "webp";
  if (bytes.starts_with("GIF87a") || bytes.starts_with("GIF89a")) return "gif";
  return "";
}

// 只检查容器签名，不在 HTTP 线程解码整个视频。
bool matchesContainer(std::string_view bytes, const std::string &ext) {
  if (ext == "png") return bytes.starts_with("\x89PNG\r\n\x1a\n");
  if (ext == "jpg" || ext == "jpeg") return bytes.starts_with("\xff\xd8\xff");
  if (ext == "gif") return bytes.starts_with("GIF87a") || bytes.starts_with("GIF89a");
  if (ext == "webp" || ext == "wav")
    return bytes.size() >= 12 && bytes.starts_with("RIFF") &&
           bytes.substr(8, 4) == (ext == "wav" ? "WAVE" : "WEBP");
  if (ext == "mp4" || ext == "m4a")
    return bytes.size() >= 12 && bytes.substr(4, 4) == "ftyp";
  if (ext == "mp3" || ext == "aac")
    return bytes.starts_with("ID3") ||
           (bytes.size() >= 2 && static_cast<unsigned char>(bytes[0]) == 0xff &&
            (static_cast<unsigned char>(bytes[1]) & 0xe0) == 0xe0);
  return false;
}

size_t maxBytesForCategory(const std::string &category) {
  if (category == "images") {
    return kMaxImageBytes;
  }
  if (category == "audio") {
    return kMaxAudioBytes;
  }
  if (category == "video") {
    return kMaxVideoBytes;
  }
  return 0;
}

std::string buildMediaRelativePath(const std::string &category,
                                   const std::string &filename) {
  const auto prefix = std::getenv("HEARTLAKE_PUBLIC_PREFIX");
  return std::string(prefix ? prefix : "") + "/api/media/" + category + "/" + filename;
}

std::string buildMediaUrl(const HttpRequestPtr &req, const std::string &category,
                          const std::string &filename) {
  const auto path = buildMediaRelativePath(category, filename);
  const auto forwardedHost = heartlake::utils::trimAscii(req->getHeader("X-Forwarded-Host"));
  const auto host =
      !forwardedHost.empty() ? forwardedHost : heartlake::utils::trimAscii(req->getHeader("Host"));
  if (host.empty()) {
    return path;
  }

  auto scheme = heartlake::utils::trimAscii(req->getHeader("X-Forwarded-Proto"));
  if (scheme.empty()) {
    scheme = heartlake::utils::trimAscii(req->getHeader("X-Scheme"));
  }
  if (scheme.empty()) {
    scheme = "http";
  }

  return scheme + "://" + host + path;
}

std::filesystem::path resolveMediaPath(const std::string &category,
                                       const std::string &filename) {
  return std::filesystem::path(drogon::app().getUploadPath()) / category /
         filename;
}

ValidationResult validateMediaLocation(const std::string &category,
                                       const std::string &filename) {
  if (!isSafePathComponent(category) || !isSafePathComponent(filename)) {
    return ValidationResult::invalid("媒体路径不安全");
  }
  auto categoryValidation = Validator::checkPathTraversal(category, "媒体目录");
  if (!categoryValidation) {
    return categoryValidation;
  }
  return Validator::checkPathTraversal(filename, "媒体文件");
}

} // namespace

void MediaController::upload(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }

    drogon::MultiPartParser parser;
    if (parser.parse(req) != 0) {
      callback(ResponseUtil::badRequest("上传请求格式不正确"));
      return;
    }

    const auto &files = parser.getFiles();
    if (files.size() != 1) {
      callback(ResponseUtil::badRequest("每次请选择一个文件"));
      return;
    }

    const auto &file = files.front();
    const auto originalName = heartlake::utils::trimAscii(file.getFileName());
    if (originalName.empty()) {
      callback(ResponseUtil::badRequest("文件名不能为空"));
      return;
    }

    const auto detectedImageExt = detectImageExtension(file.fileContent());
    auto extension = extractFileExtension(originalName);
    auto category = inferCategory(extension);
    if (!detectedImageExt.empty()) {
      extension = detectedImageExt;
      category = "images";
    } else {
      const std::vector<std::string> allowedExtensions = {
          "jpg", "jpeg", "png", "webp", "gif", "mp3", "wav", "aac", "m4a", "mp4"};
      const auto extensionValidation =
          Validator::fileExtension(originalName, allowedExtensions, "上传文件");
      if (!extensionValidation) {
        callback(ResponseUtil::badRequest(extensionValidation.errorMessage));
        return;
      }
    }
    if (category.empty()) {
      callback(ResponseUtil::badRequest("暂不支持该文件类型"));
      return;
    }

    const auto maxBytes = maxBytesForCategory(category);
    const auto fileSize = file.fileLength();
    if (fileSize == 0) {
      callback(ResponseUtil::badRequest("上传文件不能为空"));
      return;
    }
    if (maxBytes == 0 || fileSize > maxBytes) {
      callback(ResponseUtil::badRequest(category == "images"
                                            ? "图片大小不能超过 5MB"
                                            : (category == "audio"
                                                   ? "音频大小不能超过 20MB"
                                                   : "视频大小不能超过 50MB")));
      return;
    }

    if (!matchesContainer(file.fileContent(), extension)) {
      callback(ResponseUtil::badRequest("文件内容与扩展名不匹配"));
      return;
    }

    const auto uploadDir = std::filesystem::path(drogon::app().getUploadPath()) /
                           category;
    std::error_code ec;
    std::filesystem::create_directories(uploadDir, ec);
    if (ec) {
      LOG_ERROR << "Failed to create upload directory: " << uploadDir.string()
                << ", error: " << ec.message();
      callback(ResponseUtil::internalError("创建上传目录失败"));
      return;
    }

    const auto timestamp = std::chrono::duration_cast<std::chrono::milliseconds>(
                               std::chrono::system_clock::now().time_since_epoch())
                               .count();
    const auto generatedFilename =
        "share_" + std::to_string(timestamp) + "_" + IdGenerator::generateUUID() + "." +
        extension;
    const auto targetPath = uploadDir / generatedFilename;
    if (file.saveAs(targetPath.string()) != 0) {
      LOG_ERROR << "Failed to save uploaded file to " << targetPath.string();
      callback(ResponseUtil::internalError("保存上传文件失败"));
      return;
    }

    Json::Value data;
    data["filename"] = generatedFilename;
    data["original_name"] = originalName;
    data["category"] = category;
    data["media_type"] = category == "images"
                             ? "image"
                             : (category == "audio" ? "audio" : "video");
    data["size_bytes"] = static_cast<Json::UInt64>(fileSize);
    data["path"] = buildMediaRelativePath(category, generatedFilename);
    data["relative_url"] = data["path"];
    data["url"] = buildMediaUrl(req, category, generatedFilename);

    data["media_id"] = generatedFilename;
    try {
      drogon::app().getDbClient("default")->execSqlSync(
          "INSERT INTO media_uploads(media_id,owner_id,media_type,path,size_bytes) "
          "VALUES ($1,$2,$3,$4,$5)",
          generatedFilename, *userIdOpt, data["media_type"].asString(),
          data["path"].asString(), static_cast<int64_t>(fileSize));
    } catch (...) {
      std::filesystem::remove(targetPath, ec);
      if (ec) LOG_ERROR << "Failed to remove unregistered upload: " << ec.message();
      throw;
    }
    callback(ResponseUtil::success(data, "上传成功"));
  } catch (const std::exception &e) {
    LOG_ERROR << "Media upload error: " << e.what();
    callback(ResponseUtil::internalError("上传失败"));
  }
}

void MediaController::serve(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &category, const std::string &filename) {
  try {
    static const std::array<std::string_view, 3> allowedCategories = {
        "images", "audio", "video"};
    if (std::find(allowedCategories.begin(), allowedCategories.end(),
                  category) == allowedCategories.end()) {
      callback(ResponseUtil::notFound("文件不存在"));
      return;
    }

    const auto locationValidation = validateMediaLocation(category, filename);
    if (!locationValidation) {
      callback(ResponseUtil::badRequest(locationValidation.errorMessage));
      return;
    }

    const auto path = resolveMediaPath(category, filename);
    std::error_code ec;
    if (!std::filesystem::exists(path, ec) ||
        !std::filesystem::is_regular_file(path, ec)) {
      callback(ResponseUtil::notFound("文件不存在"));
      return;
    }

    const auto size = std::filesystem::file_size(path);
    const auto &range = req->getHeader("Range");
    drogon::HttpResponsePtr response;
    if (range.empty()) {
      response = drogon::HttpResponse::newFileResponse(path.string());
    } else {
      static const std::regex bytes(R"(^bytes=([0-9]{0,18})-([0-9]{0,18})$)");
      std::smatch match;
      size_t begin = size, end = size ? size - 1 : 0;
      if (std::regex_match(range, match, bytes)) {
        if (match[1].length()) {
          begin = std::stoull(match[1].str());
          if (match[2].length()) {
            end = std::min<size_t>(end, std::stoull(match[2].str()));
          }
        } else if (match[2].length()) {
          begin = size - std::min<size_t>(size, std::stoull(match[2].str()));
        }
      }
      if (begin >= size || begin > end) {
        response = drogon::HttpResponse::newHttpResponse();
        response->setStatusCode(drogon::k416RequestedRangeNotSatisfiable);
        response->addHeader("Content-Range", "bytes */" + std::to_string(size));
      } else {
        response = drogon::HttpResponse::newFileResponse(path.string(), begin, end - begin + 1);
      }
    }
    response->addHeader("Accept-Ranges", "bytes");
    response->addHeader("X-Content-Type-Options", "nosniff");
    response->addHeader("Cache-Control", "private, max-age=86400");
    callback(response);
  } catch (const std::exception &e) {
    LOG_ERROR << "Serve media error: " << e.what();
    callback(ResponseUtil::internalError("读取文件失败"));
  }
}
