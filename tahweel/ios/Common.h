// محوّل — تعريفات مشتركة بين ملفات الجزء الأصلي
#import <UIKit/UIKit.h>
#import <PDFKit/PDFKit.h>
#import <ImageIO/ImageIO.h>

// سجل التشخيص (آخر 300 سطر) + سبب آخر عطل
void TLog(NSString *fmt, ...);
NSString *TDiagText(void);

// المجلدات
NSString *TInDir(void);    // ملفات الإدخال المؤقتة
NSString *TOutDir(void);   // المخرجات (تظهر في تطبيق الملفات)
NSString *TUniquePath(NSString *dir, NSString *name); // اسم غير مكرر

// سجل الملفات: كل ملف له معرّف ومسار
NSMutableDictionary *TFiles(void);
NSDictionary *TRegister(NSString *path, BOOL isOutput); // يضيف الملف ويرجع وصفه للواجهة
NSString *TPathFor(NSString *fid);

// الصيغ
NSArray *TWritableFormats(void);      // [{key,ext,uti,label}]
NSDictionary *TFormatForKey(NSString *key);
NSDictionary *TFormatForUTI(NSString *uti);

// أدوات الصور
CGImageRef TLoadImage(NSString *path, NSInteger maxPx, BOOL flattenWhite, CGSize *origSize) CF_RETURNS_RETAINED;
BOOL TWriteImage(CGImageRef img, NSString *path, NSString *uti, double quality, NSDictionary *meta);
NSData *TJPEGData(CGImageRef img, double quality);
NSString *TThumbDataURL(NSString *path, BOOL isPDF);

// أدوات البي دي إف
PDFDocument *TOpenPDF(NSString *path, NSString *password, NSString **err);

// العمليات — كل واحدة ترجع {outputs:[مسارات], note}
typedef void (^TProgress)(NSInteger done, NSInteger total);
NSDictionary *TRunPDF(NSString *tool, NSArray *files, NSDictionary *opts, TProgress prog);
NSDictionary *TRunImage(NSString *tool, NSArray *files, NSDictionary *opts, TProgress prog);
