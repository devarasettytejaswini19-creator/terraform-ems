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


def _claims(event):
    auth = event.get("requestContext", {}).get("authorizer", {})
    return auth.get("jwt", {}).get("claims", {})


def _roles(event):
    raw = _claims(event).get("cognito:groups", "")
    return set(str(raw).strip("[]").replace(",", " ").split()) or {"Employee"}


def get_me(event):
    claims = _claims(event)
    if not claims.get("sub"):
        return _resp(401, {"error": "not logged in"})
    item = table.get_item(Key={"empId": claims["sub"]}).get("Item")
    return _resp(200, {"empId": claims["sub"], "roles": sorted(_roles(event)), "profile": item})


def resume_url(event):
    sub = _claims(event).get("sub")
    if not sub:
        return _resp(401, {"error": "not logged in"})
    from botocore.config import Config
    region = os.environ["AWS_REGION"]
    s3 = boto3.client("s3", region_name=region,
        endpoint_url="https://s3.%s.amazonaws.com" % region,
        config=Config(signature_version="s3v4", s3={"addressing_style": "virtual"}))
    key = "resumes/%s.pdf" % sub
    url = s3.generate_presigned_url("put_object", ExpiresIn=300,
        Params={"Bucket": os.environ["RESUME_BUCKET"], "Key": key, "ContentType": "application/pdf"})
    table.update_item(Key={"empId": sub}, UpdateExpression="SET resumeKey = :k",
        ExpressionAttributeValues={":k": key})
    return _resp(200, {"uploadUrl": url, "key": key})


def leaves(event, route):
    c = _claims(event)
    me = c.get("sub")
    if not me:
        return _resp(401, {"error": "not logged in"})
    boss = bool(_roles(event) & {"Manager", "Admin"})
    names = {"#l": "leaves"}
    if route == "GET /leaves":
        if boss:
            items, kw = [], {}
            while True:
                r = table.scan(**kw)
                items += r.get("Items", [])
                if "LastEvaluatedKey" not in r:
                    break
                kw["ExclusiveStartKey"] = r["LastEvaluatedKey"]
        else:
            items = [table.get_item(Key={"empId": me}).get("Item") or {}]
        return _resp(200, [dict(v, empId=i["empId"], leaveId=k)
                           for i in items for k, v in i.get("leaves", {}).items()])
    if route == "POST /leaves":
        from datetime import date
        import uuid
        d = _body(event) or {}
        try:
            start, end = date.fromisoformat(d["from"]), date.fromisoformat(d["to"])
        except (KeyError, TypeError, ValueError):
            return _resp(400, {"error": "choose both dates"})
        if end < start:
            return _resp(400, {"error": "end date is before start date"})
        item = {"from": d["from"], "to": d["to"], "reason": str(d.get("reason", ""))[:200],
                "email": c.get("email", "unknown"), "status": "Pending"}
        table.update_item(Key={"empId": me}, UpdateExpression="SET #l = if_not_exists(#l, :e)",
            ExpressionAttributeNames=names, ExpressionAttributeValues={":e": {}})
        table.update_item(Key={"empId": me}, UpdateExpression="SET #l.#id = :v",
            ExpressionAttributeNames={"#l": "leaves", "#id": uuid.uuid4().hex},
            ExpressionAttributeValues={":v": item})
        return _resp(201, item)
    ids = event["pathParameters"]
    status = (_body(event) or {}).get("status")
    if not boss or ids["empId"] == me:
        return _resp(403, {"error": "forbidden"})
    if status not in ("Approved", "Rejected"):
        return _resp(400, {"error": "bad status"})
    try:
        table.update_item(Key={"empId": ids["empId"]},
            UpdateExpression="SET #l.#id.#s = :s, #l.#id.decidedBy = :by",
            ConditionExpression="#l.#id.#s = :p",
            ExpressionAttributeNames={"#l": "leaves", "#id": ids["leaveId"], "#s": "status"},
            ExpressionAttributeValues={":s": status, ":by": me, ":p": "Pending"})
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return _resp(409, {"error": "already decided or not found"})
        raise
    return _resp(200, {"status": status})


def extras(event, route):
    me = _claims(event).get("sub")
    if not me:
        return _resp(401, {"error": "not logged in"})
    if route == "PUT /me":
        d = _body(event) or {}
        name = str(d.get("name", "")).strip()[:60]
        dept = str(d.get("department", "")).strip()[:40]
        if not name or not dept:
            return _resp(400, {"error": "enter name and department"})
        table.update_item(Key={"empId": me}, UpdateExpression="SET #n = :n, department = :d",
            ExpressionAttributeNames={"#n": "name"}, ExpressionAttributeValues={":n": name, ":d": dept})
        return _resp(200, {"saved": True})
    if not _roles(event) & {"Manager", "Admin"}:
        return _resp(403, {"error": "forbidden"})
    items, kw = [], {}
    while True:
        r = table.scan(**kw)
        items += [i for i in r.get("Items", []) if not i["empId"].startswith("AUDIT#")]
        if "LastEvaluatedKey" not in r:
            break
        kw["ExclusiveStartKey"] = r["LastEvaluatedKey"]
    out = {"employees": 0, "resumes": 0, "departments": {}, "leaves": {"Pending": 0, "Approved": 0, "Rejected": 0}}
    for i in items:
        out["resumes"] += 1 if i.get("resumeKey") else 0
        if i.get("name"):
            out["employees"] += 1
            d = i.get("department") or "Not set"
            out["departments"][d] = out["departments"].get(d, 0) + 1
        for l in i.get("leaves", {}).values():
            out["leaves"][l["status"]] += 1
    return _resp(200, out)


def users(event, route):
    if "Admin" not in _roles(event):
        return _resp(403, {"error": "forbidden"})
    idp = boto3.client("cognito-idp")
    pool = _claims(event)["iss"].rsplit("/", 1)[1]
    found = []
    for page in idp.get_paginator("list_users").paginate(UserPoolId=pool):
        found += page["Users"]
    if route == "GET /users":
        out = []
        for u in found:
            attrs = {x["Name"]: x["Value"] for x in u["Attributes"]}
            groups = idp.admin_list_groups_for_user(UserPoolId=pool, Username=u["Username"])["Groups"]
            out.append({"username": u["Username"], "email": attrs.get("email", ""),
                        "roles": [g["GroupName"] for g in groups]})
        return _resp(200, out)
    name = event["pathParameters"]["username"]
    role = (_body(event) or {}).get("role")
    if role not in ("Employee", "Manager", "Admin"):
        return _resp(400, {"error": "bad role"})
    if name == _claims(event).get("sub"):
        return _resp(403, {"error": "you cannot change your own role"})
    if name not in [u["Username"] for u in found]:
        return _resp(404, {"error": "user not found"})
    idp.admin_add_user_to_group(UserPoolId=pool, Username=name, GroupName=role)
    for other in {"Employee", "Manager", "Admin"} - {role}:
        idp.admin_remove_user_from_group(UserPoolId=pool, Username=name, GroupName=other)
    return _resp(200, {"role": role})


def handler(event, context):
    route = event.get("routeKey")
    if "/users" in str(route):
        return users(event, route)
    if route in ("PUT /me", "GET /report"):
        return extras(event, route)
    if "/leaves" in str(route):
        return leaves(event, route)
    if route == "GET /me":
        return get_me(event)
    if route == "POST /me/resume-url":
        return resume_url(event)

    rules = {
        "GET /employees": (list_employees, {"Manager", "Admin"}),
        "POST /employees": (lambda: create_employee(event), {"Admin"}),
        "PUT /employees/{empId}": (lambda: update_employee(event), {"Admin"}),
        "DELETE /employees/{empId}": (lambda: delete_employee(event), {"Admin"}),
    }
    if route not in rules:
        return _resp(404, {"error": "route not found"})
    action, allowed = rules[route]
    if not _roles(event) & allowed:
        return _resp(403, {"error": "forbidden"})
    return action()


_inner = handler


def handler(event, context):
    from datetime import datetime, timezone
    import uuid
    route = str(event.get("routeKey"))
    if route == "GET /audit":
        if "Admin" not in _roles(event):
            return _resp(403, {"error": "forbidden"})
        items, kw = [], {}
        while True:
            r = table.scan(**kw)
            items += [i for i in r.get("Items", []) if i["empId"].startswith("AUDIT#")]
            if "LastEvaluatedKey" not in r:
                break
            kw["ExclusiveStartKey"] = r["LastEvaluatedKey"]
        return _resp(200, sorted(items, key=lambda i: i["empId"], reverse=True)[:50])
    body = _body(event)
    target = (event.get("pathParameters") or {}).get("username") or (event.get("pathParameters") or {}).get("empId") or (body if isinstance(body, dict) else {}).get("empId", "")
    if str(target).startswith("AUDIT#"):
        return _resp(403, {"error": "audit records cannot be changed"})
    res = _inner(event, context)
    if route == "GET /employees" and res["statusCode"] == 200:
        rows = [i for i in json.loads(res["body"]) if not i["empId"].startswith("AUDIT#")]
        return _resp(200, rows)
    if not route.startswith("GET ") and res["statusCode"] < 300:
        now = datetime.now(timezone.utc).isoformat(timespec="seconds")
        table.put_item(Item={"empId": "AUDIT#%s#%s" % (now, uuid.uuid4().hex[:6]), "time": now,
            "who": _claims(event).get("email", "unknown"), "action": route, "target": str(target)})
    return res
