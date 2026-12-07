"""Docker 컨테이너 안에서 실행하는 로컬 AWS 실습."""
import argparse
import json
import os
from pathlib import Path

import boto3
from botocore.exceptions import ClientError

ENDPOINT = "https://127.0.0.1:9297"
STATE = Path.home() / ".aws/emulator/9297"
BUCKET = "study-photos"
KEY = "originals/hill.svg"
REGION = "us-east-1"


def client(service, credentials=None):
    return boto3.client(service, region_name=REGION, endpoint_url=ENDPOINT,
                        verify=str(STATE / "ca.pem"), **(credentials or {}))


def endpoint():
    identity = client("sts").get_caller_identity()
    print(ENDPOINT, REGION, identity["Arn"], sep="\n")


def object_roundtrip():
    s3 = client("s3")
    if BUCKET not in [bucket["Name"] for bucket in s3.list_buckets()["Buckets"]]:
        s3.create_bucket(Bucket=BUCKET)
    photo = Path("photo.svg").read_bytes()
    s3.put_object(Bucket=BUCKET, Key=KEY, Body=photo, ContentType="image/svg+xml")
    result = s3.get_object(Bucket=BUCKET, Key=KEY)
    if result["Body"].read() != photo:
        raise RuntimeError("원본과 내려받은 객체가 다릅니다.")
    print(f"s3://{BUCKET}/{KEY}  {len(photo)} bytes  원본과 일치")


def prepare_role(name, action, account):
    iam = client("iam")
    arn = f"arn:aws:iam::{account}:role/{name}"
    trust = {"Effect": "Allow", "Principal": {"AWS": f"arn:aws:iam::{account}:root"},
             "Action": "sts:AssumeRole"}
    try:
        iam.create_role(RoleName=name, AssumeRolePolicyDocument=json.dumps(
            {"Version": "2012-10-17", "Statement": [trust]}))
    except iam.exceptions.EntityAlreadyExistsException:
        pass
    policy = {"Effect": "Allow", "Action": action, "Resource": f"arn:aws:s3:::{BUCKET}/{KEY}"}
    iam.put_role_policy(RoleName=name, PolicyName="PhotoAccess", PolicyDocument=json.dumps(
        {"Version": "2012-10-17", "Statement": [policy]}))
    return arn


def role_client(arn):
    credentials = client("sts").assume_role(RoleArn=arn, RoleSessionName="photo-lab")["Credentials"]
    return client("s3", {"aws_access_key_id": credentials["AccessKeyId"],
                         "aws_secret_access_key": credentials["SecretAccessKey"],
                         "aws_session_token": credentials["SessionToken"]})


def roles(prepare_only=False):
    account = client("sts").get_caller_identity()["Account"]
    for name, action in [("PhotoReader", "s3:GetObject"), ("PhotoWriter", "s3:PutObject")]:
        arn = prepare_role(name, action, account)
        if prepare_only:
            print(name, action)
            continue
        s3 = role_client(arn)
        try:
            data = s3.get_object(Bucket=BUCKET, Key=KEY)["Body"].read()
        except ClientError as error:
            if name != "PhotoWriter" or error.response["Error"]["Code"] != "AccessDenied":
                raise
            print(name, "GetObject → AccessDenied")
        else:
            if name != "PhotoReader" or data != Path("photo.svg").read_bytes():
                raise RuntimeError(f"{name}의 읽기 결과가 예상과 다릅니다.")
            print(name, "GetObject → 원본과 일치")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("lesson", choices=["endpoint", "object", "roles", "prepare-roles"])
    args = parser.parse_args()
    os.environ.update(AWS_CONFIG_FILE=str(STATE / "config"),
                      AWS_SHARED_CREDENTIALS_FILE=str(STATE / "emulator_credentials"),
                      AWS_EC2_METADATA_DISABLED="true")
    {"endpoint": endpoint, "object": object_roundtrip, "roles": roles,
     "prepare-roles": lambda: roles(prepare_only=True)}[args.lesson]()
