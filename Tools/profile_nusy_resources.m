// Read-only sampler. Mach CPU ticks are converted to nanoseconds. GPU is SYSTEM-WIDE.
// No microphone, prompts, process arguments, privileged access or app setting changes.
#import <Foundation/Foundation.h>
#import <IOKit/IOKitLib.h>
#include <libproc.h>
#include <sys/resource.h>
#include <mach/mach_time.h>
#include <time.h>
#include <unistd.h>

static double monotonic(void) {
    struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec + t.tv_nsec / 1e9;
}
static uint64_t cpuNanoseconds(uint64_t ticks) {
    static mach_timebase_info_data_t scale;
    if (!scale.denom) mach_timebase_info(&scale);
    return (uint64_t)((long double)ticks * scale.numer / scale.denom);
}
static NSDictionary *gpu(void) {
    io_service_t device = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AGXAccelerator"));
    if (!device) return @{@"available": @NO, @"scope": @"whole system"};
    CFTypeRef raw = IORegistryEntryCreateCFProperty(device, CFSTR("PerformanceStatistics"), kCFAllocatorDefault, 0);
    IOObjectRelease(device);
    NSDictionary *stats = CFBridgingRelease(raw);
    if (![stats isKindOfClass:NSDictionary.class]) return @{@"available": @NO, @"scope": @"whole system"};
    NSMutableDictionary *result = [@{@"available": @YES, @"scope": @"whole system, includes other apps"} mutableCopy];
    for (NSString *key in @[@"Device Utilization %", @"Renderer Utilization %", @"Tiler Utilization %", @"In use system memory"]) {
        if ([stats[key] isKindOfClass:NSNumber.class]) result[key] = stats[key];
    }
    return result;
}
static NSArray *processes(void) {
    int count = proc_listallpids(NULL, 0);
    if (count < 0) return @[];
    NSMutableData *pids = [NSMutableData dataWithLength:(count + 256) * sizeof(pid_t)];
    count = proc_listallpids(pids.mutableBytes, (int)pids.length);
    NSMutableArray *result = [NSMutableArray array];
    for (int i = 0; i < count && i < pids.length / sizeof(pid_t); i++) {
        pid_t pid = ((pid_t *)pids.mutableBytes)[i];
        char path[PROC_PIDPATHINFO_MAXSIZE] = {0};
        if (proc_pidpath(pid, path, sizeof(path)) <= 0) continue;
        NSString *full = [NSString stringWithUTF8String:path];
        NSString *name = full.lastPathComponent;
        NSString *lower = name.lowercaseString;
        BOOL app = [full isEqualToString:@"/Applications/NotchUser.app/Contents/MacOS/NotchUser"];
        BOOL probe = [lower hasPrefix:@"nusy-ai-workload"];
        BOOL system = ([full hasPrefix:@"/System/"] || [full hasPrefix:@"/usr/libexec/"]) &&
            ([lower containsString:@"model"] || [lower containsString:@"intelligen"] ||
             [lower containsString:@"inference"] || [lower containsString:@"generat"] ||
             [lower containsString:@"mlhost"] || [lower containsString:@"mlruntime"] ||
             [lower containsString:@"neural"] || [lower containsString:@"ane"] ||
             [lower containsString:@"speech"] || [lower containsString:@"recognition"]);
        if (!app && !probe && !system) continue;
        struct rusage_info_v6 r = {0};
        int status = proc_pid_rusage(pid, RUSAGE_INFO_V6, (rusage_info_t *)&r);
        if (status != 0) {
            [result addObject:@{@"pid": @(pid), @"name": name, @"accessible": @NO}];
            continue;
        }
        [result addObject:@{@"pid": @(pid), @"name": name, @"accessible": @YES,
            @"kind": app ? @"app" : probe ? @"production backend benchmark" : @"system service; shared attribution",
            @"cpuNS": @(cpuNanoseconds(r.ri_user_time + r.ri_system_time)), @"cpuMachTicks": @(r.ri_user_time + r.ri_system_time), @"start": @(r.ri_proc_start_abstime),
            @"residentBytes": @(r.ri_resident_size), @"footprintBytes": @(r.ri_phys_footprint),
            @"neuralFootprintBytes": @(r.ri_neural_footprint), @"idleWakeups": @(r.ri_pkg_idle_wkups)}];
    }
    // ps exposes cumulative CPU for protected shared services. Cache this separate,
    // lower-resolution source for one second; never turn denied counters into zeros.
    static double sampled = -100;
    static NSMutableDictionary *shared;
    if (monotonic() - sampled >= 1) {
        shared = [NSMutableDictionary dictionary];
        NSMutableArray *ids = [NSMutableArray array];
        for (NSDictionary *row in result) if (![row[@"accessible"] boolValue]) [ids addObject:[row[@"pid"] stringValue]];
        if (ids.count) {
            NSTask *task = [NSTask new]; NSPipe *pipe = [NSPipe pipe];
            task.executableURL = [NSURL fileURLWithPath:@"/bin/ps"];
            task.arguments = @[@"-p", [ids componentsJoinedByString:@","], @"-o", @"pid=,time=,rss="];
            task.standardOutput = pipe; task.standardError = NSFileHandle.fileHandleWithNullDevice;
            if ([task launchAndReturnError:nil]) {
                NSData *data = [pipe.fileHandleForReading readDataToEndOfFile]; [task waitUntilExit];
                NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
                for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
                    NSArray *parts = [[line componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
                    if (parts.count != 3) continue;
                    double seconds = 0;
                    for (NSString *component in [parts[1] componentsSeparatedByString:@":"]) seconds = seconds * 60 + component.doubleValue;
                    shared[@([parts[0] intValue])] = @{@"cpuNS": @((uint64_t)(seconds * 1e9)), @"residentBytes": @([parts[2] longLongValue] * 1024)};
                }
            }
        }
        sampled = monotonic();
    }
    for (NSUInteger i = 0; i < result.count; i++) {
        NSDictionary *row = result[i], *extra = shared[row[@"pid"]];
        if ([row[@"accessible"] boolValue] || !extra) continue;
        NSMutableDictionary *merged = [row mutableCopy]; [merged addEntriesFromDictionary:extra];
        merged[@"accessible"] = @YES; merged[@"limited"] = @YES;
        merged[@"kind"] = @"system service; shared attribution";
        merged[@"cpuSource"] = @"ps cumulative CPU, 10 ms resolution, sampled every second";
        merged[@"counterMonotonic"] = @(sampled); merged[@"start"] = @0;
        result[i] = merged;
    }
    return result;
}
int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc > 1 && strcmp(argv[1], "--self-check") == 0) {
            struct rusage_info_v6 a = {0}, b = {0}; struct rusage first, last;
            getrusage(RUSAGE_SELF, &first); proc_pid_rusage(getpid(), RUSAGE_INFO_V6, (rusage_info_t *)&a);
            double start = monotonic(); volatile double value = 1;
            while (monotonic() - start < 0.2) value *= 1.0000000001;
            getrusage(RUSAGE_SELF, &last); proc_pid_rusage(getpid(), RUSAGE_INFO_V6, (rusage_info_t *)&b);
            double expected = last.ru_utime.tv_sec + last.ru_stime.tv_sec - first.ru_utime.tv_sec - first.ru_stime.tv_sec +
                (last.ru_utime.tv_usec + last.ru_stime.tv_usec - first.ru_utime.tv_usec - first.ru_stime.tv_usec) / 1e6;
            double actual = (cpuNanoseconds(b.ri_user_time + b.ri_system_time) - cpuNanoseconds(a.ri_user_time + a.ri_system_time)) / 1e9;
            printf("{\"getrusageSeconds\":%.9f,\"convertedProcSeconds\":%.9f}\n", expected, actual);
            return expected > 0.05 && fabs(expected - actual) < 0.01 ? 0 : 4;
        }
        double seconds = argc > 1 ? atof(argv[1]) : 20;
        double interval = argc > 2 ? atof(argv[2]) : 0.25;
        if (!(seconds > 0 && seconds <= 600 && interval >= 0.1 && interval <= 10)) return 2;
        double until = monotonic() + seconds;
        do {
            @autoreleasepool {
                NSDictionary *sample = @{@"monotonic": @(monotonic()), @"epoch": @([NSDate date].timeIntervalSince1970),
                    @"gpu": gpu(), @"processes": processes()};
                NSData *json = [NSJSONSerialization dataWithJSONObject:sample options:NSJSONWritingSortedKeys error:nil];
                if (!json) return 3;
                fwrite(json.bytes, 1, json.length, stdout); fputc('\n', stdout); fflush(stdout);
            }
            usleep((useconds_t)(interval * 1000000));
        } while (monotonic() < until);
    }
    return 0;
}
