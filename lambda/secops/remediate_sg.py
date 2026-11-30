import os
import boto3

# 1. Verbindung zu den AWS-Diensten EC2 und SNS aufbauen
ec2 = boto3.client("ec2")
sns = boto3.client("sns")

# 2. Die Adresse unseres SNS-Topics aus den Umgebungsvariablen lesen
SNS_TOPIC_ARN = os.environ["SNS_TOPIC_ARN"]


def lambda_handler(event, context):
    # Wichtige Daten aus dem EventBridge-Ereignis herausholen
    detail = event.get("detail", {})
    params = detail.get("requestParameters", {})
    group_id = params.get("groupId")
    rules = params.get("ipPermissions", {}).get("items", [])

    # Jede neu hinzugefügte Firewall-Regel einzeln prüfen
    for rule in rules:
        protocol = rule.get("ipProtocol")
        from_port = rule.get("fromPort")
        to_port = rule.get("toPort")

        # Prüfen, ob Port 22 (SSH) oder "Alle Ports" (-1) betroffen sind
        port_22_open = (from_port == 22) or (protocol == "-1")

        # Prüfen, ob die Regel für das gesamte Internet (0.0.0.0/0) gilt
        ip_ranges = rule.get("ipRanges", {}).get("items", [])
        for ip in ip_ranges:
            if port_22_open and ip.get("cidrIp") == "0.0.0.0/0":
                # Unsichere Regel für 0.0.0.0/0 wieder löschen
                bad_rule = {
                    "IpProtocol": protocol,
                    "IpRanges": [{"CidrIp": "0.0.0.0/0"}],
                }
                if from_port is not None:
                    bad_rule["FromPort"] = from_port
                    bad_rule["ToPort"] = to_port

                ec2.revoke_security_group_ingress(
                    GroupId=group_id,
                    IpPermissions=[bad_rule],
                )

                # Alarm per E-Mail über SNS verschicken
                sns.publish(
                    TopicArn=SNS_TOPIC_ARN,
                    Subject=f"SecOps Alarm: Port 22 in {group_id} geschlossen",
                    Message=f"Offener SSH-Zugriff (0.0.0.0/0) in {group_id} wurde automatisch entfernt.",
                )
                print(f"Port 22 erfolgreich geschlossen in {group_id}")

    return {"statusCode": 200, "body": "Prüfung abgeschlossen"}
    return {"statusCode": 200, "body": "Prüfung abgeschlossen"}