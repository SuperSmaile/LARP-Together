#pragma once
#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"
#include "EdGraph/EdGraphPin.h"
#include "LarpToolsLibrary.generated.h"

class UBlueprint;
class UUserDefinedEnum;
class UActorComponent;

UCLASS()
class LARPTOOLS_API ULarpToolsLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()
public:

	UFUNCTION(BlueprintCallable, Category = "LarpTools")
	static bool SetSCSNodeGuid(UBlueprint* Blueprint, FName VariableName, const FString& Guid);

	UFUNCTION(BlueprintCallable, Category = "LarpTools")
	static UActorComponent* AddSCSComponent(UBlueprint* Blueprint, TSubclassOf<UActorComponent> ComponentClass, FName VariableName, FName ParentVariableName);

	UFUNCTION(BlueprintCallable, Category = "LarpTools")
	static FString DescribeComponents(UBlueprint* Blueprint);

	UFUNCTION(BlueprintCallable, Category = "LarpTools")
	static UActorComponent* GetInheritedComponentOverride(UBlueprint* ChildBlueprint, FName VariableName);

	UFUNCTION(BlueprintCallable, Category = "LarpTools")
	static int32 SetUserEnumCount(UUserDefinedEnum* Enum, int32 Count);

	UFUNCTION(BlueprintCallable, Category = "LarpTools")
	static FEdGraphPinType GetEnumPinType(UEnum* Enum);

	UFUNCTION(BlueprintCallable, Category = "LarpTools")
	static bool SetPropertyFromText(UObject* Object, FName PropertyName, const FString& Text);

	UFUNCTION(BlueprintCallable, Category = "LarpTools")
	static FString GetPropertyText(UObject* Object, FName PropertyName);
};
