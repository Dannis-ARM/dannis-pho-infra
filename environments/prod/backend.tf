terraform {
  backend "oss" {
    bucket  = "dannis-tfstate-1469991194280974"
    prefix  = "dannis-pho-infra/prod"
    region  = "cn-hangzhou"
    encrypt = true

    tablestore_table    = "terraform_state_lock"
    tablestore_endpoint = "https://dannis-tfstate.cn-hangzhou.ots.aliyuncs.com"
  }
}
