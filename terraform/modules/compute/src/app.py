import json
import os
from decimal import Decimal

import boto3
from botocore.exceptions import ClientError

table = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])


def _default(o):
    if isinstance(o, Decimal):
        return int(o) if o == o.to_integral_value() else float(o)
    raise TypeError


def _resp(code, body):
    return {
        "statusCode": code,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(body, default=_default),
    }


def _body(event):
    try:
        return json.loads(event.get("body") or "{}")
    except json.JSONDecodeError:
        return None


def list_employees():
    items, kwargs = [], {}
    while True:
        r = table.scan(**kwargs)
        items.extend(r.get("Items", []))
        if "LastEvaluatedKey" not in r:
            return _resp(200, items)
        kwargs["ExclusiveStartKey"] = r["LastEvaluatedKey"]


def create_employee(event):
    data = _body(event)
    if not data or not data.get("empId"):
        return _resp(400, {"error": "empId is required"})
    try:
        table.put_item(Item=data, ConditionExpression="attribute_not_exists(empId)")
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return _resp(409, {"error": "empId already exists"})
        raise
    return _resp(201, data)


def update_employee(event):
    emp_id = event["pathParameters"]["empId"]
    data = _body(event) or {}
    data.pop("empId", None)
    if not data:
        return _resp(400, {"error": "nothing to update"})
    names, values, sets = {}, {}, []
    for i, (k, v) in enumerate(data.items()):
        names["#k%d" % i] = k
        values[":v%d" % i] = v
        sets.append("#k%d = :v%d" % (i, i))
    try:
        r = table.update_item(
            Key={"empId": emp_id},
            UpdateExpression="SET " + ", ".join(sets),
            ExpressionAttributeNames=names,
            ExpressionAttributeValues=values,
            ConditionExpression="attribute_exists(empId)",
            ReturnValues="ALL_NEW",
        )
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return _resp(404, {"error": "employee not found"})
        raise
    return _resp(200, r["Attributes"])


def delete_employee(event):
    emp_id = event["pathParameters"]["empId"]
    try:
        table.delete_item(Key={"empId": emp_id}, ConditionExpression="attribute_exists(empId)")
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return _resp(404, {"error": "employee not found"})
        raise
    return _resp(200, {"deleted": emp_id})


def handler(event, context):
    route = event.get("routeKey")
    if route == "GET /employees":
        return list_employees()
    if route == "POST /employees":
        return create_employee(event)
    if route == "PUT /employees/{empId}":
        return update_employee(event)
    if route == "DELETE /employees/{empId}":
        return delete_employee(event)
    return _resp(404, {"error": "route not found"})
