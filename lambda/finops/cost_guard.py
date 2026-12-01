import os
import boto3

# 1. Setup: AWS-Werkzeuge und SNS-Adresse laden
ec2 = boto3.client("ec2")
sns = boto3.client("sns")
SNS_TOPIC_ARN = os.environ["SNS_TOPIC_ARN"]


# 2. Startpunkt für AWS Lambda (handler = "cost_guard.lambda_handler")
def lambda_handler(event, context):
    findings = []
    monthly_waste = 0.0

    # Ungenutzte EBS-Volumes suchen (Status: available)
    volumes = ec2.describe_volumes(
        Filters=[{"Name": "status", "Values": ["available"]}]
    )["Volumes"]

    for vol in volumes:
        vol_id = vol["VolumeId"]
        size_gb = vol["Size"]
        cost = round(size_gb * 0.10, 2)
        monthly_waste += cost
        findings.append(f"- EBS Volume {vol_id} ({size_gb} GB): ca. ${cost}/Monat")

    # Ungenutzte Elastic IPs suchen (ohne AssociationId)
    addresses = ec2.describe_addresses()["Addresses"]
    for addr in addresses:
        if "AssociationId" not in addr:
            ip = addr.get("PublicIp", "unbekannt")
            alloc_id = addr.get("AllocationId", "")
            cost = 3.60
            monthly_waste += cost
            findings.append(f"- Elastic IP {ip} ({alloc_id}): ca. ${cost}/Monat")

    # Bericht über unser bestehendes SNS-Topic senden
    if findings:
        subject = f"FinOps Alert: ${monthly_waste:.2f}/Monat Einsparpotenzial"
        body = (
            "Folgende ungenutzte AWS-Ressourcen verursachen laufende Kosten:\n\n"
            + "\n".join(findings)
            + f"\n\nGeschaetzte Verschwendung: ${monthly_waste:.2f} pro Monat."
        )
    else:
        subject = "FinOps Report: Keine ungenutzten Ressourcen ($0.00)"
        body = "Taeglicher FinOps-Check abgeschlossen: Keine ungenutzten EBS-Volumes oder Elastic IPs gefunden."

    sns.publish(TopicArn=SNS_TOPIC_ARN, Subject=subject[:100], Message=body)

    return {
        "statusCode": 200,
        "findings_count": len(findings),
        "estimated_monthly_waste_usd": round(monthly_waste, 2),
    }