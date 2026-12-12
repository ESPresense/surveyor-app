#pragma once
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    int id;
    double timestamp;
    const float *deviceToMap;
    const float *opticalToMap;
    const float *depthMeters;
    int width, height;
    double fx, fy, cx, cy;
    bool matched;
    bool poseOnly;
} SurveyorNode;

typedef void (*SurveyorReceiver)(void *context, const SurveyorNode *node);

bool surveyorOpen(void *object, const char *path, bool localizing, bool rebuild,
                  void *context, SurveyorReceiver receive);
bool surveyorStep(void *object, double timestamp, float *deviceToMap,
                  void *context, SurveyorReceiver receive);
int surveyorClose(void *object, bool save, void *context, SurveyorReceiver receive);

#ifdef __cplusplus
}
#endif
