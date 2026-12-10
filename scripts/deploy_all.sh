#!/usr/bin/env bash
# Deploy ulang seluruh sistem di AWS Learner Lab (Sandbox menghapus resource tiap sesi).
# Jalankan di AWS CloudShell dari root repo:  bash scripts/deploy_all.sh
set -euo pipefail
export AWS_PAGER=""
REGION=us-east-1
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
ROLE="arn:aws:iam::${ACCOUNT}:role/LabRole"
FN=incident-api
TABLE=incidents

echo "[1/5] Tabel DynamoDB (dibuat lewat Lambda+LabRole, karena CreateTable ditolak untuk voclabs)"
if ! aws dynamodb describe-table --table-name $TABLE --region $REGION >/dev/null 2>&1; then
  TMP=$(mktemp -d)
  cat > $TMP/mk.py <<'PY'
import boto3
def handler(e, c):
    boto3.client("dynamodb").create_table(
        TableName="incidents",
        AttributeDefinitions=[{"AttributeName": "incident_id", "AttributeType": "S"}],
        KeySchema=[{"AttributeName": "incident_id", "KeyType": "HASH"}],
        BillingMode="PAY_PER_REQUEST")
    return "ok"
PY
  (cd $TMP && zip -q mk.zip mk.py)
  aws lambda create-function --function-name make-table --runtime python3.12 --role "$ROLE" \
    --handler mk.handler --zip-file fileb://$TMP/mk.zip --region $REGION >/dev/null
  aws lambda wait function-active-v2 --function-name make-table --region $REGION
  aws lambda invoke --function-name make-table --region $REGION $TMP/out.json >/dev/null
  aws dynamodb wait table-exists --table-name $TABLE --region $REGION
  aws lambda delete-function --function-name make-table --region $REGION
fi

echo "[2/5] Lambda CRUD ($FN)"
TMP2=$(mktemp -d)
(cd src && zip -q $TMP2/fn.zip lambda_function.py)
if aws lambda get-function --function-name $FN --region $REGION >/dev/null 2>&1; then
  aws lambda update-function-code --function-name $FN --zip-file fileb://$TMP2/fn.zip --region $REGION >/dev/null
else
  aws lambda create-function --function-name $FN --runtime python3.12 --role "$ROLE" \
    --handler lambda_function.lambda_handler --timeout 10 \
    --environment "Variables={TABLE_NAME=$TABLE}" --zip-file fileb://$TMP2/fn.zip --region $REGION >/dev/null
fi
aws lambda wait function-active-v2 --function-name $FN --region $REGION

echo "[3/5] Function URL (auth NONE untuk pengujian)"
aws lambda add-permission --function-name $FN --statement-id url1 --action lambda:InvokeFunctionUrl \
  --principal "*" --function-url-auth-type NONE --region $REGION >/dev/null 2>&1 || true
aws lambda add-permission --function-name $FN --statement-id url2 --action lambda:InvokeFunction \
  --principal "*" --region $REGION >/dev/null 2>&1 || true
URL=$(aws lambda create-function-url-config --function-name $FN --auth-type NONE --region $REGION \
  --query FunctionUrl --output text 2>/dev/null || \
  aws lambda get-function-url-config --function-name $FN --region $REGION --query FunctionUrl --output text)
echo "$URL" > ~/url.txt
sleep 8
curl -s "$URL"; echo

echo "[4/5] Metric filter dan alarm CloudWatch"
aws logs create-log-group --log-group-name /aws/lambda/$FN --region $REGION 2>/dev/null || true
aws logs put-metric-filter --log-group-name /aws/lambda/$FN --filter-name ValidationFailed \
  --filter-pattern '"validation_failed"' \
  --metric-transformations metricName=ValidationFailed,metricNamespace=IncidentAPI,metricValue=1 --region $REGION
aws cloudwatch put-metric-alarm --alarm-name incident-validation-failed --namespace IncidentAPI \
  --metric-name ValidationFailed --statistic Sum --period 60 --evaluation-periods 1 --threshold 5 \
  --comparison-operator GreaterThanOrEqualToThreshold --treat-missing-data notBreaching --region $REGION

echo "[5/5] Selesai. URL tersimpan di ~/url.txt (jangan dipublikasikan)."
