# 2025-11-25T16:48:15.095441200
import vitis

client = vitis.create_client()
client.set_workspace(path="ZYNQ_Filter")

vitis.dispose()

