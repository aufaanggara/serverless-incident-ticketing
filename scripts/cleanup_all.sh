#!/usr/bin/env bash
# Hapus semua resource proyek. Aman dijalankan berulang (error "not found" diabaikan).
export AWS_PAGER=""
R=us-east-1
aws lambda delete-function-url-config --function-name incident-api --region $R 2>/dev/null
aws lambda delete-function --function-name incident-api --region $R 2>/dev/null
aws lambda delete-function --function-name make-table --region $R 2>/dev/null
aws dynamodb delete-table --table-name incidents --region $R >/dev/null 2>&1
aws dynamodb wait table-not-exists --table-name incidents --region $R 2>/dev/null
aws cloudwatch delete-alarms --alarm-names incident-validation-failed --region $R 2>/dev/null
aws logs delete-metric-filter --log-group-name /aws/lambda/incident-api --filter-name ValidationFailed --region $R 2>/dev/null
aws logs delete-log-group --log-group-name /aws/lambda/incident-api --region $R 2>/dev/null
rm -f ~/url.txt
echo "Verifikasi:"
aws dynamodb list-tables --region $R
aws lambda list-functions --region $R --query "Functions[?starts_with(FunctionName,'incident') || FunctionName=='make-table'].FunctionName"
aws cloudwatch describe-alarms --alarm-names incident-validation-failed --region $R --query "MetricAlarms[].AlarmName"
