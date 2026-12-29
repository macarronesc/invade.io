#include "backup_file_picker.h"

#include "core/config/engine.h"
#include "core/object/class_db.h"

#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static const unsigned long long MAX_IMPORT_BYTES = 2000000ULL;

@interface GodotBackupPicker : NSObject <UIDocumentPickerDelegate>
@property(nonatomic, assign) BackupFilePicker *owner;
@property(nonatomic, copy) NSString *path;
@property(nonatomic, assign) BOOL exporting;
@property(nonatomic, assign) BOOL active;
- (void)pickOpen:(NSString *)path;
- (void)pickExport:(NSString *)path;
@end

@implementation GodotBackupPicker

- (UIViewController *)topPresenter {
	UIWindow *keyWindow = nil;
	for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
		if (scene.activationState != UISceneActivationStateForegroundActive || ![scene isKindOfClass:[UIWindowScene class]]) {
			continue;
		}
		UIWindowScene *windowScene = (UIWindowScene *)scene;
		for (UIWindow *window in windowScene.windows) {
			if (window.isKeyWindow) {
				keyWindow = window;
				break;
			}
		}
		if (!keyWindow && windowScene.windows.count > 0) {
			keyWindow = windowScene.windows.firstObject;
		}
		if (keyWindow) {
			break;
		}
	}
	UIViewController *presenter = keyWindow.rootViewController;
	while (presenter.presentedViewController) {
		presenter = presenter.presentedViewController;
	}
	return presenter;
}

- (void)notifyFailed {
	self.active = NO;
	if (self.owner) {
		self.owner->picker_failed();
	}
}

- (void)present:(UIDocumentPickerViewController *)picker {
	UIViewController *presenter = [self topPresenter];
	if (!presenter) {
		[self notifyFailed];
		return;
	}
	picker.delegate = self;
	[presenter presentViewController:picker animated:YES completion:nil];
}

- (void)pickOpen:(NSString *)path {
	if (self.active || path.length == 0) {
		[self notifyFailed];
		return;
	}
	self.active = YES;
	self.path = path;
	self.exporting = NO;
	dispatch_async(dispatch_get_main_queue(), ^{
		UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
			initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];
		[self present:picker];
	});
}

- (void)pickExport:(NSString *)path {
	if (self.active || path.length == 0 || ![NSFileManager.defaultManager fileExistsAtPath:path]) {
		[self notifyFailed];
		return;
	}
	self.active = YES;
	self.path = path;
	self.exporting = YES;
	dispatch_async(dispatch_get_main_queue(), ^{
		NSURL *url = [NSURL fileURLWithPath:path];
		UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
			initForExportingURLs:@[url] asCopy:YES];
		[self present:picker];
	});
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
	if (urls.count == 0) {
		[self notifyFailed];
		return;
	}
	if (self.exporting) {
		self.active = NO;
		if (self.owner) {
			self.owner->picker_exported();
		}
		return;
	}

	NSURL *source = urls[0];
	NSString *destPath = [self.path copy];
	if (destPath.length == 0) {
		[self notifyFailed];
		return;
	}

	dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
		BOOL scoped = [source startAccessingSecurityScopedResource];
		BOOL copied = NO;
		NSNumber *isRegular = nil;
		NSNumber *fileSize = nil;
		NSError *error = nil;
		BOOL okMeta = [source getResourceValue:&isRegular forKey:NSURLIsRegularFileKey error:&error] &&
			[source getResourceValue:&fileSize forKey:NSURLFileSizeKey error:&error];
		if (okMeta && isRegular.boolValue && fileSize != nil && fileSize.unsignedLongLongValue <= MAX_IMPORT_BYTES) {
			NSURL *destination = [NSURL fileURLWithPath:destPath];
			NSFileManager *manager = NSFileManager.defaultManager;
			[manager removeItemAtURL:destination error:nil];
			copied = [manager copyItemAtURL:source toURL:destination error:&error];
			if (!copied && error) {
				NSLog(@"[BackupFilePicker] Copy failed: %@", error.localizedDescription);
			}
		} else {
			NSLog(@"[BackupFilePicker] Rejected selected file (regular=%@, size=%@, error=%@)",
				isRegular, fileSize, error.localizedDescription);
		}
		if (scoped) {
			[source stopAccessingSecurityScopedResource];
		}
		dispatch_async(dispatch_get_main_queue(), ^{
			self.active = NO;
			if (!self.owner) {
				return;
			}
			const char *utf8 = destPath.UTF8String;
			if (copied && utf8 != nullptr) {
				self.owner->picker_file_selected(String::utf8(utf8));
			} else {
				self.owner->picker_failed();
			}
		});
	});
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
	self.active = NO;
	if (self.owner) {
		self.owner->picker_canceled();
	}
}

@end

static BackupFilePicker *backup_file_picker = nullptr;

void BackupFilePicker::_bind_methods() {
	ClassDB::bind_method(D_METHOD("pick_open", "destination_path"), &BackupFilePicker::pick_open);
	ClassDB::bind_method(D_METHOD("pick_export", "source_path"), &BackupFilePicker::pick_export);
	ADD_SIGNAL(MethodInfo("file_selected", PropertyInfo(Variant::STRING, "path")));
	ADD_SIGNAL(MethodInfo("exported"));
	ADD_SIGNAL(MethodInfo("canceled"));
	ADD_SIGNAL(MethodInfo("failed"));
}

BackupFilePicker::BackupFilePicker() {
	_picker = [[GodotBackupPicker alloc] init];
	_picker.owner = this;
}

BackupFilePicker::~BackupFilePicker() {
	if (_picker) {
		_picker.owner = nullptr;
	}
	_picker = nil;
}

void BackupFilePicker::pick_open(const String &destination_path) {
	NSString *path = [NSString stringWithUTF8String:destination_path.utf8().get_data()];
	[_picker pickOpen:path];
}

void BackupFilePicker::pick_export(const String &source_path) {
	NSString *path = [NSString stringWithUTF8String:source_path.utf8().get_data()];
	[_picker pickExport:path];
}

void BackupFilePicker::picker_file_selected(const String &path) {
	emit_signal("file_selected", path);
}

void BackupFilePicker::picker_exported() {
	emit_signal("exported");
}

void BackupFilePicker::picker_canceled() {
	emit_signal("canceled");
}

void BackupFilePicker::picker_failed() {
	emit_signal("failed");
}

__attribute__((visibility("default"))) void backup_file_picker_init() {
	ClassDB::register_class<BackupFilePicker>();
	backup_file_picker = memnew(BackupFilePicker);
	Engine::get_singleton()->add_singleton(Engine::Singleton("BackupFilePicker", backup_file_picker));
}

__attribute__((visibility("default"))) void backup_file_picker_deinit() {
	if (backup_file_picker) {
		Engine::get_singleton()->remove_singleton("BackupFilePicker");
		memdelete(backup_file_picker);
		backup_file_picker = nullptr;
	}
}
