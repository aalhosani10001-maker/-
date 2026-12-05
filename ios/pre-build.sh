#!/usr/bin/env bash
# ينسخ صفحات التطبيق إلى داخل الحزمة قبل البناء
set -e
rm -rf Resources/web && mkdir -p Resources/web && cp -r ../web/. Resources/web/
