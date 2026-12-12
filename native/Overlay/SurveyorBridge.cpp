#include "SurveyorBridge.h"
#include "RTABMapApp.h"
#include <rtabmap/core/Memory.h>
#include <rtabmap/core/Rtabmap.h>
#include <rtabmap/utilite/UFile.h>
#include <rtabmap/utilite/UTimer.h>

using rtabmap::Transform;

struct SurveyorBridge {
    RTABMapApp &app;
    void *context;
    SurveyorReceiver receive;

    void publish(int id, const Transform &pose, const rtabmap::SensorData *data = nullptr,
                 double timestamp = 0, bool matched = false)
    {
        if (id <= 0 || pose.isNull()) return;
        SurveyorNode node{};
        node.id = id;
        node.timestamp = timestamp;
        node.deviceToMap = pose.data();
        node.matched = matched;
        node.poseOnly = !data;
        cv::Mat depth, confidence, meters;
        Transform optical;
        if (data && data->cameraModels().size() == 1) {
            const auto &model = data->cameraModels().front();
            depth = data->depthRaw();
            confidence = data->depthConfidenceRaw();
            if (depth.empty() && !data->depthOrRightCompressed().empty()) {
                data->uncompressDataConst(nullptr, &depth, nullptr, nullptr, nullptr, nullptr, nullptr, &confidence);
            }
            if (model.isValidForProjection() && model.imageWidth() > 0 && model.imageHeight() > 0 &&
                !depth.empty() && (depth.type() == CV_16UC1 || depth.type() == CV_32FC1)) {
                depth.convertTo(meters, CV_32FC1, depth.type() == CV_16UC1 ? 0.001 : 1.0);
                if (confidence.type() == CV_8UC1 && confidence.size() == meters.size()) {
                    meters.setTo(0, confidence < 50);
                }
                optical = pose * model.localTransform();
                const double scaleX = double(meters.cols) / model.imageWidth();
                const double scaleY = double(meters.rows) / model.imageHeight();
                node.width = meters.cols;
                node.height = meters.rows;
                node.fx = model.fx() * scaleX;
                node.fy = model.fy() * scaleY;
                node.cx = model.cx() * scaleX;
                node.cy = model.cy() * scaleY;
                node.opticalToMap = optical.data();
                node.depthMeters = meters.ptr<float>();
            }
        }
        receive(context, &node);
    }

    bool open(const char *path, bool localizing, bool rebuild)
    {
        if (app.rtabmapThread_ || UFile::exists(path) != localizing) return false;
        app.localizationMode_ = localizing;
        app.appendMode_ = false;
        app.mapToOdom_.setIdentity();
        app.mappingParameters_ = {
            {"Rtabmap/TimeThr", "0"}, {"Rtabmap/MemoryThr", "0"},
            {"Rtabmap/DetectionRate", "2"}, {"Rtabmap/ImageBufferSize", "1"},
            {"Mem/LocalizationReadOnly", "true"}, {"Mem/LoadVisualLocalFeaturesOnInit", "false"},
            {"Mem/NotLinkedNodesKept", "false"}, {"Mem/RehearsalSimilarity", "0.3"},
            {"Mem/SaveDepth16Format", "true"}, {"Mem/ImagePostDecimation", "2"},
            {"DbSqlite3/InMemory", "false"}, {"DbSqlite3/CacheSize", "2000"},
            {"Kp/DetectorStrategy", "6"}, {"Vis/FeatureType", "6"},
            {"Kp/MaxFeatures", "400"}, {"Vis/MaxFeatures", "400"},
            {"RGBD/OptimizeFromGraphEnd", "false"}, {"Optimizer/Strategy", "2"},
            {"RGBD/ProximityBySpace", "true"}, {"RGBD/OptimizeMaxError", "2"},
            {"RGBD/MaxOdomCacheSize", "10"}, {"RGBD/LinearUpdate", "0.15"},
            {"RGBD/AngularUpdate", "0.12"}
        };
        app.rtabmap_ = new rtabmap::Rtabmap();
        app.rtabmapThread_ = new rtabmap::RtabmapThread(app.rtabmap_);
        app.rtabmap_->init(app.getRtabmapParameters(), path);
        const auto *memory = app.rtabmap_->getMemory();
        if (!memory || memory->getDatabaseVersion() == "0.0.0" || !UFile::exists(path)) return false;
        if (localizing) {
            const auto &poses = app.rtabmap_->getLocalOptimizedPoses();
            if (!memory->isReadOnly() || !memory->getLastWorkingSignature(true) ||
                poses.lower_bound(1) == poses.end()) return false;
            app.rtabmap_->setInitialPose(Transform());
            if (rebuild) {
                for (const auto &entry : poses) {
                    if (entry.first <= 0) continue;
                    auto data = memory->getNodeData(entry.first, true, false, false, false);
                    publish(entry.first, entry.second, &data);
                }
            }
        }
        app.rtabmapThread_->setDetectorRate(2);
        app.rtabmapThread_->setDataBufferSize(1);
        app.surveyStartEpoch_ = UTimer::now();
        return true;
    }

    void drain(double offset)
    {
        std::list<rtabmap::RtabmapEvent *> pending;
        {
            boost::mutex::scoped_lock lock(app.rtabmapMutex_);
            pending.swap(app.rtabmapEvents_);
        }
        for (auto *event : pending) {
            std::unique_ptr<rtabmap::RtabmapEvent> owner(event);
            const auto &stats = event->getStats();
            if (stats.stamp() < app.surveyStartEpoch_ || stats.mapCorrection().isNull()) continue;
            app.mapToOdom_ = stats.mapCorrection();
            const auto &signature = stats.getLastSignatureData();
            const bool matched = stats.loopClosureId() > 0 || stats.proximityDetectionId() > 0;
            if (app.localizationMode_) {
                if (!signature.getPose().isNull()) {
                    publish(signature.id(), app.mapToOdom_ * signature.getPose(),
                            &signature.sensorData(), stats.stamp() - offset, matched);
                }
            } else {
                const auto &poses = stats.poses();
                if (matched) {
                    for (const auto &entry : poses) publish(entry.first, entry.second);
                }
                const auto current = poses.find(signature.id());
                if (current != poses.end()) {
                    publish(current->first, current->second, &signature.sensorData(), stats.stamp() - offset);
                }
            }
        }
    }

    bool step(double timestamp, float *output)
    {
        if (!app.camera_) return false;
        const double offset = app.camera_->getStampEpochOffset();
        drain(offset);
        Transform device;
        cv::Mat covariance;
        if (!app.camera_->getPose(timestamp + offset, device, covariance, 0)) return false;
        const Transform corrected = app.mapToOdom_ * device;
        std::copy_n(corrected.data(), 12, output);
        return true;
    }

    int close(bool save)
    {
        if (!app.rtabmapThread_) return 0;
        app.setPausedMapping(true);
        if (app.camera_) drain(app.camera_->getStampEpochOffset());
        app.stopCamera();
        int count = 0;
        if (save && !app.localizationMode_) {
            for (const auto &entry : app.rtabmap_->getLocalOptimizedPoses()) {
                if (entry.first > 0 && !entry.second.isNull()) {
                    publish(entry.first, entry.second);
                    ++count;
                }
            }
        }
        app.rtabmapThread_->close(save && !app.localizationMode_);
        delete app.rtabmapThread_;
        app.rtabmapThread_ = nullptr;
        app.rtabmap_ = nullptr;
        return count;
    }
};

bool surveyorOpen(void *object, const char *path, bool localizing, bool rebuild,
                  void *context, SurveyorReceiver receive)
{
    SurveyorBridge bridge{*static_cast<RTABMapApp *>(object), context, receive};
    try {
        return bridge.open(path, localizing, rebuild);
    } catch (const std::exception &) {
        return false;
    }
}

bool surveyorStep(void *object, double timestamp, float *deviceToMap,
                  void *context, SurveyorReceiver receive)
{
    SurveyorBridge bridge{*static_cast<RTABMapApp *>(object), context, receive};
    return bridge.step(timestamp, deviceToMap);
}

int surveyorClose(void *object, bool save, void *context, SurveyorReceiver receive)
{
    SurveyorBridge bridge{*static_cast<RTABMapApp *>(object), context, receive};
    return bridge.close(save);
}
